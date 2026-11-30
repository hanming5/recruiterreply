using System.Text.Json;
using RecruiterReply.Services;

namespace RecruiterReply.Tests.Services;

public sealed class DeterministicAiServiceTests
{
    [Fact]
    public async Task ToolResponsesAreStableAndParseable()
    {
        var service = new DeterministicAiService();

        using var analysis = JsonDocument.Parse(await service.AnalyzeRecruiterMessageAsync("hello", null, null));
        using var comparison = JsonDocument.Parse(await service.CompareOffersAsync("{}", "{}"));

        Assert.Equal(80, analysis.RootElement.GetProperty("opportunityScore").GetInt32());
        Assert.Equal("Offer one has the higher estimated value.", comparison.RootElement.GetProperty("recommendation").GetString());
        Assert.Equal("Thanks for reaching out. I am interested in learning more about the opportunity.",
            await service.GenerateReplyAsync("interested", "hello", null, null, null));
    }
}
