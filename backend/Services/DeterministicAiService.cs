using System.Text.Json;

namespace RecruiterReply.Services;

/// <summary>
/// Stable, local responses for authenticated Dev smoke tests. This provider is
/// enabled only through the explicit OpenAI:Provider=deterministic setting.
/// </summary>
public sealed class DeterministicAiService : IOpenAIService
{
    public Task<string> AnalyzeRecruiterMessageAsync(string message, string? companyName, string? jobTitle) =>
        Task.FromResult(JsonSerializer.Serialize(new
        {
            compensationMentioned = "$150,000 base",
            jobType = "Full-time",
            redFlags = Array.Empty<string>(),
            questionsToAsk = new[] { "What are the next steps?" },
            suggestedResponse = "Thanks for reaching out. I would be happy to learn more.",
            opportunityScore = 80
        }));

    public Task<string> GenerateReplyAsync(string replyType, string message, decimal? minPay, string? workArrangement, string? notes) =>
        Task.FromResult("Thanks for reaching out. I am interested in learning more about the opportunity.");

    public Task<string> CompareOffersAsync(string offerOneJson, string offerTwoJson) =>
        Task.FromResult(JsonSerializer.Serialize(new
        {
            estimatedAnnualValueOne = 160000m,
            estimatedAnnualValueTwo = 150000m,
            prosOne = new[] { "Higher estimated value" },
            prosTwo = new[] { "Comparable opportunity" },
            consOne = Array.Empty<string>(),
            consTwo = new[] { "Lower estimated value" },
            riskLevelOne = "Low",
            riskLevelTwo = "Low",
            recommendation = "Offer one has the higher estimated value.",
            bestOffer = "Offer one"
        }));

    public Task<string> GenerateTriageReplyAsync(TriageReplyContext context, CancellationToken cancellationToken = default) =>
        Task.FromResult("Thanks for sharing the opportunity. I would be happy to discuss the next steps.");

    public Task<RecruiterFacts> ExtractRecruiterFactsAsync(string subject, string from, string body, CancellationToken cancellationToken = default) =>
        Task.FromResult(new RecruiterFacts
        {
            IsRecruiter = true,
            Title = "Software Engineer",
            Company = "Dev Smoke Company",
            WorkMode = "remote",
            Skills = ["software engineering"]
        });
}
