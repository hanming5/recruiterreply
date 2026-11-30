import axios, { AxiosError, AxiosRequestConfig } from 'axios';
import { clearLegacyAuthState, ensureCsrfToken, isCookieAuthEnabled } from './authMode';
import {
  AnalyzeMessageRequest,
  AnalyzeMessageResponse,
  GenerateReplyRequest,
  GenerateReplyResponse,
  CompareOffersRequest,
  CompareOffersResponse,
} from '../types/index';
import { createTraceparent, reportTelemetry } from './telemetry';

// API configuration - runtime config.js (deploy-time) takes priority, then
// build-time Vite env vars for local dev, then a relative-path default.
const runtimeApiBaseUrl = typeof window !== 'undefined' ? window.__APP_CONFIG__?.API_BASE_URL : undefined;
const API_BASE_URL =
  runtimeApiBaseUrl && !runtimeApiBaseUrl.startsWith('__RUNTIME_')
    ? runtimeApiBaseUrl
    : import.meta.env.VITE_API_BASE_URL || import.meta.env.VITE_API_URL || '/api';

// Create axios instance with base configuration
const api = axios.create({
  baseURL: API_BASE_URL,
  withCredentials: true,
  headers: {
    'Content-Type': 'application/json',
  },
  timeout: 30000, // 30 second timeout
});

api.interceptors.request.use(
  async (config) => {
    if (['post', 'put', 'patch', 'delete'].includes((config.method || 'get').toLowerCase())) {
      const csrfToken = await ensureCsrfToken(API_BASE_URL);
      if (csrfToken) config.headers['X-CSRF-TOKEN'] = csrfToken;
    }
    const token = !isCookieAuthEnabled() && typeof window !== 'undefined'
      ? window.localStorage.getItem('authToken')
      : null;
    if (token) {
      config.headers.Authorization = `Bearer ${token}`;
    }
    config.headers.traceparent = createTraceparent();
    return config;
  },
  (error) => Promise.reject(error)
);

// Error handler for all requests
api.interceptors.response.use(
  (response) => response,
  async (error: AxiosError) => {
    const request = error.config as (AxiosRequestConfig & { _csrfRetried?: boolean }) | undefined;
    const responseData = error.response?.data as { error?: unknown } | undefined;
    const method = (request?.method || '').toLowerCase();
    const csrfRejected = error.response?.status === 400
      && ['post', 'put', 'patch', 'delete'].includes(method)
      && (error.response?.headers?.['x-rr-csrf-rejected'] === 'true'
        || responseData?.error === 'csrf_token_invalid');
    if (csrfRejected && request && !request._csrfRetried) {
      request._csrfRetried = true;
      const csrfToken = await ensureCsrfToken(API_BASE_URL, true);
      if (csrfToken) {
        request.headers = request.headers ?? {};
        request.headers['X-CSRF-TOKEN'] = csrfToken;
        return api.request(request);
      }
    }
    reportTelemetry({
      eventName: 'ApiRequestFailed', severity: error.response?.status && error.response.status >= 500 ? 'Error' : 'Warning',
      traceId: error.response?.headers?.['x-trace-id'],
      metadata: { component: 'api', statusCode: String(error.response?.status ?? 0), errorType: error.code ?? 'HttpError' },
    });
    if (error.response?.status === 401) {
      if (!isCookieAuthEnabled()) clearLegacyAuthState();
      if (window.location.pathname !== '/login') {
        window.location.href = '/login';
      }
    }

    // Enhance error messages
    if (error.response?.status === 500) {
      console.error('Server error:', error.response?.data);
    } else if (error.code === 'ECONNABORTED') {
      console.error('Request timeout - backend may not be running');
    }
    return Promise.reject(error);
  }
);

export const analysisService = {
  analyzeMessage: async (request: AnalyzeMessageRequest): Promise<AnalyzeMessageResponse> => {
    try {
      const response = await api.post<AnalyzeMessageResponse>('/analyze-recruiter-message', request);
      return response.data;
    } catch (error) {
      throw handleApiError(error);
    }
  },
};

export const replyService = {
  generateReply: async (request: GenerateReplyRequest): Promise<GenerateReplyResponse> => {
    try {
      const response = await api.post<GenerateReplyResponse>('/generate-reply', request);
      return response.data;
    } catch (error) {
      throw handleApiError(error);
    }
  },
};

export const comparisonService = {
  compareOffers: async (request: CompareOffersRequest): Promise<CompareOffersResponse> => {
    try {
      const response = await api.post<CompareOffersResponse>('/compare-offers', request);
      return response.data;
    } catch (error) {
      throw handleApiError(error);
    }
  },
};

// Helper function to provide user-friendly error messages
function handleApiError(error: unknown): Error {
  if (error instanceof AxiosError) {
    const status = error.response?.status;
    if (status !== 500 && error.response?.data?.error) {
      return Object.assign(new Error(error.response.data.error), { status });
    }
    if (status === 500) {
      return Object.assign(new Error('The server could not complete this request. Please try again shortly.'), { status });
    }
    if (error.code === 'ECONNABORTED') {
      return Object.assign(new Error('Request timeout. Is the backend running on port 5002?'), { status });
    }
    if (!error.response) {
      return Object.assign(new Error('Cannot connect to backend. Make sure it\'s running on http://localhost:5002'), { status });
    }
    return error;
  }
  return error instanceof Error ? error : new Error('Unknown error');
}

export function getUserFacingApiError(error: unknown, fallback: string): string {
  const axiosError = error instanceof AxiosError ? error : null;
  const status = axiosError?.response?.status ?? (error as { status?: number } | null)?.status;
  const responseData = axiosError?.response?.data as { error?: unknown } | undefined;
  const code = responseData?.error;
  const message = error instanceof Error ? error.message : undefined;
  if (code === 'csrf_token_invalid' || message === 'csrf_token_invalid' || status === 401) {
    return 'Your session expired. Please refresh the page and sign in again.';
  }
  if (status === 403) return 'You are not authorized to perform this action.';
  if (typeof code === 'string' && code.length > 0) return code;
  if (message) return message;
  if (status === 502) return 'The AI service is temporarily unavailable. Please try again shortly.';
  if (status === 500) return 'Something went wrong on the server. Please try again shortly.';
  if (error instanceof Error && error.message) return error.message;
  return fallback;
}

// 402 means the caller's plan quota is exhausted (see backend QuotaExceededException) —
// used by the analyze/reply/compare forms to show an upgrade prompt instead of a generic error.
export function isQuotaExceededError(error: unknown): boolean {
  if (error instanceof AxiosError) {
    return error.response?.status === 402;
  }
  if (error instanceof Error) {
    return (error as Error & { status?: number }).status === 402;
  }
  return false;
}

export default api;
