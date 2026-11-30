using RecruiterReply.Models;
using RecruiterReply.Services;
using RecruiterReply.Extensions;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace RecruiterReply.Controllers;

[ApiController]
[Route("api")]
[Authorize]
public class ReplyController : ControllerBase
{
    private readonly IReplyService _replyService;
    private readonly ILogger<ReplyController> _logger;

    public ReplyController(IReplyService replyService, ILogger<ReplyController> logger)
    {
        _replyService = replyService;
        _logger = logger;
    }

    [HttpPost("generate-reply")]
    public async Task<IActionResult> GenerateReply([FromBody] GenerateReplyRequest request)
    {
        try
        {
            var userId = User.GetRequiredUserId();
            var result = await _replyService.GenerateReplyAsync(request, userId);
            return Ok(result);
        }
        catch (ArgumentException ex)
        {
            return BadRequest(new { error = ex.Message });
        }
        catch (QuotaExceededException ex)
        {
            return StatusCode(402, new { error = ex.Message, upgradeRequired = true });
        }
        catch (InvalidOperationException ex)
        {
            _logger.LogWarning(ex, "OpenAI operation failed in GenerateReply");
            return StatusCode(502, new { error = "The AI service is temporarily unavailable. Please try again shortly." });
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Error in GenerateReply");
            return StatusCode(500, new { error = "An error occurred while generating the reply" });
        }
    }
}
