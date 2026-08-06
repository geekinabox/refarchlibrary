namespace Contoso.WebApp.Middleware;

public class StructuredLoggingMiddleware
{
    private readonly RequestDelegate _next;
    private readonly ILogger<StructuredLoggingMiddleware> _logger;

    public StructuredLoggingMiddleware(RequestDelegate next, ILogger<StructuredLoggingMiddleware> logger)
    {
        _next = next;
        _logger = logger;
    }

    public async Task InvokeAsync(HttpContext context)
    {
        var start = Stopwatch.GetTimestamp();
        var requestMethod = context.Request.Method;
        var requestPath = context.Request.Path;
        var traceId = context.TraceIdentifier;

        _logger.LogInformation(
            "HTTP {RequestMethod} {RequestPath} started — TraceId: {TraceId}",
            requestMethod, requestPath, traceId);

        try
        {
            await _next(context);
        }
        catch (Exception ex)
        {
            var elapsed = Stopwatch.GetElapsedTime(start);
            _logger.LogError(
                ex,
                "HTTP {RequestMethod} {RequestPath} FAILED after {ElapsedMs}ms — StatusCode: {StatusCode}, TraceId: {TraceId}",
                requestMethod, requestPath, elapsed.TotalMilliseconds, 500, traceId);
            throw;
        }

        var elapsedOk = Stopwatch.GetElapsedTime(start);
        var statusCode = context.Response.StatusCode;

        if (statusCode >= 500)
        {
            _logger.LogError(
                "HTTP {RequestMethod} {RequestPath} completed with {StatusCode} in {ElapsedMs}ms — TraceId: {TraceId}",
                requestMethod, requestPath, statusCode, elapsedOk.TotalMilliseconds, traceId);
        }
        else if (statusCode >= 400)
        {
            _logger.LogWarning(
                "HTTP {RequestMethod} {RequestPath} completed with {StatusCode} in {ElapsedMs}ms — TraceId: {TraceId}",
                requestMethod, requestPath, statusCode, elapsedOk.TotalMilliseconds, traceId);
        }
        else
        {
            _logger.LogInformation(
                "HTTP {RequestMethod} {RequestPath} completed with {StatusCode} in {ElapsedMs}ms — TraceId: {TraceId}",
                requestMethod, requestPath, statusCode, elapsedOk.TotalMilliseconds, traceId);
        }
    }
}

public static class StructuredLoggingMiddlewareExtensions
{
    public static IApplicationBuilder UseStructuredLogging(this IApplicationBuilder builder)
    {
        return builder.UseMiddleware<StructuredLoggingMiddleware>();
    }
}