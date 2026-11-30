import React, { useState } from "react";
import { getUserFacingApiError, replyService, isQuotaExceededError } from "../services/api";
import { GenerateReplyResponse } from "../types/index";
import { useResultReveal } from "../hooks/useResultReveal";
import { trackProductEvent } from "../utils/productAnalytics";

interface ReplyGeneratorProps {
  onResult: (result: GenerateReplyResponse) => void;
}

const replyTypes = [
  {
    value: "interested",
    label: "Interested",
    description: "Express interest in the opportunity",
  },
  {
    value: "request_pay_range",
    label: "Request Pay Range",
    description: "Ask about compensation",
  },
  {
    value: "counteroffer",
    label: "Counteroffer",
    description: "Make a counteroffer on salary/terms",
  },
  {
    value: "decline",
    label: "Decline Politely",
    description: "Politely decline the opportunity",
  },
  {
    value: "followup",
    label: "Follow-up",
    description: "Follow up on a previous conversation",
  },
];

export const ReplyGenerator: React.FC<ReplyGeneratorProps> = ({ onResult }) => {
  const [replyType, setReplyType] = useState("interested");
  const [message, setMessage] = useState("");
  const [minimumPay, setMinimumPay] = useState("");
  const [workArrangement, setWorkArrangement] = useState("");
  const [notes, setNotes] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [quotaExceeded, setQuotaExceeded] = useState(false);
  const [errorRevision, setErrorRevision] = useState(0);
  const errorRef = useResultReveal<HTMLDivElement>(errorRevision);

  const showError = (message: string) => {
    setError(message);
    setErrorRevision((previous) => previous + 1);
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    setQuotaExceeded(false);

    if (!message.trim()) {
      showError("Please paste the recruiter message");
      return;
    }

    setLoading(true);
    try {
      const result = await replyService.generateReply({
        replyType,
        recruiterMessage: message,
        candidateMinimumPay: minimumPay ? parseFloat(minimumPay) : undefined,
        preferredWorkArrangement: workArrangement || undefined,
        notes: notes || undefined,
      });
      onResult(result);
    } catch (err) {
      if (isQuotaExceededError(err)) {
        trackProductEvent("feature_error", { feature: "generate", error_code: "quota_exceeded" });
        setQuotaExceeded(true);
        showError("You've reached your plan's monthly limit for reply generation.");
      } else {
        trackProductEvent("feature_error", { feature: "generate", error_code: "request_failed" });
        showError(getUserFacingApiError(err, "Failed to generate reply. Please try again."));
      }
    } finally {
      setLoading(false);
    }
  };

  return (
    <form onSubmit={handleSubmit} className="card-elevated">
      <h2 className="text-2xl font-bold mb-6 text-gray-900">
        Generate Your Reply
      </h2>

      <div className="form-group">
        <label className="form-label">Reply Type *</label>
        <div className="space-y-2">
          {replyTypes.map((type) => (
            <label
              key={type.value}
              className={`reply-option flex items-start gap-3 p-4 border-2 border-gray-200 rounded-lg cursor-pointer hover:border-accent-300 hover:bg-accent-50 transition-all${
                replyType === type.value ? " reply-option-selected" : ""
              }${loading ? " reply-option-disabled" : ""}`}
            >
              <input
                type="radio"
                name="replyType"
                value={type.value}
                checked={replyType === type.value}
                onChange={(e) => setReplyType(e.target.value)}
                className="mt-1 w-4 h-4 accent-accent-600"
                disabled={loading}
                aria-label={type.label}
              />
              <div className="flex-1">
                <div className="font-semibold text-gray-900">{type.label}</div>
                <div className="text-sm text-gray-600">{type.description}</div>
              </div>
            </label>
          ))}
        </div>
      </div>

      <div className="form-group">
        <label className="form-label">Recruiter Message *</label>
        <textarea
          value={message}
          onChange={(e) => setMessage(e.target.value)}
          className="textarea-field h-32"
          placeholder="Paste the recruiter's email or message..."
          disabled={loading}
          aria-label="Recruiter message"
          required
        />
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 gap-4 mb-6">
        <div className="form-group">
          <label className="form-label">Minimum Pay (Optional)</label>
          <div className="flex items-center gap-2">
            <span className="text-gray-600 font-semibold">$</span>
            <input
              type="number"
              value={minimumPay}
              onChange={(e) => setMinimumPay(e.target.value)}
              className="input-field flex-1"
              placeholder="e.g., 120000"
              disabled={loading}
              aria-label="Minimum pay"
            />
          </div>
        </div>

        <div className="form-group">
          <label className="form-label">Work Arrangement (Optional)</label>
          <select
            value={workArrangement}
            onChange={(e) => setWorkArrangement(e.target.value)}
            className="input-field"
            disabled={loading}
            aria-label="Work arrangement preference"
          >
            <option value="">Select arrangement</option>
            <option value="remote">🏠 Remote</option>
            <option value="hybrid">🔄 Hybrid</option>
            <option value="onsite">🏢 On-site</option>
          </select>
        </div>
      </div>

      <div className="form-group">
        <label className="form-label">Additional Notes (Optional)</label>
        <textarea
          value={notes}
          onChange={(e) => setNotes(e.target.value)}
          className="textarea-field h-20"
          placeholder="Any additional context or preferences..."
          disabled={loading}
          aria-label="Additional notes"
        />
      </div>

      {error && (
        <div ref={errorRef} tabIndex={-1} className="alert alert-error mb-6 tool-results-heading" role="alert">
          <span>⚠️</span>
          <span>{error}</span>
          {quotaExceeded && (
            <a href="/pricing" className="ml-2 font-semibold underline">
              Upgrade →
            </a>
          )}
        </div>
      )}

      <button
        type="submit"
        className="btn-primary w-full"
        disabled={loading}
        aria-busy={loading}
      >
        {loading ? (
          <>
            <span className="spinner mr-2" aria-hidden="true"></span>
            <span>Generating...</span>
          </>
        ) : (
          "✍️ Generate Reply"
        )}
      </button>
    </form>
  );
};
