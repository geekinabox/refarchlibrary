using System.Diagnostics;

namespace Contoso.WebApp.Middleware;

public class TraceparentPropagationMiddleware
{
    private readonly RequestDelegate _next;
    private const string TraceparentHeader = "traceparent";
    private const string TracestateHeader = "tracestate";

    public TraceparentPropagationMiddleware(RequestDelegate next)
    {
        _next = next;
    }

    public async Task InvokeAsync(HttpContext context)
    {
        if (context.Request.Headers.TryGetValue(TraceparentHeader, out var traceparent))
        {
            Activity.Current = new Activity("request")
                .SetParentId(traceparent!)
                .Start();

            if (context.Request.Headers.TryGetValue(TracestateHeader, out var tracestate))
            {
                Activity.Current.TraceStateString = tracestate;
            }
        }

        context.Response.OnStarting(() =>
        {
            var activity = Activity.Current;
            if (activity != null)
            {
                context.Response.Headers[TraceparentHeader] = activity.Id;
                if (!string.IsNullOrEmpty(activity.TraceStateString))
                {
                    context.Response.Headers[TracestateHeader] = activity.TraceStateString;
                }
            }
            return Task.CompletedTask;
        });

        try
        {
            await _next(context);
        }
        finally
        {
            Activity.Current?.Stop();
        }
    }
}

public static class TraceparentPropagationMiddlewareExtensions
{
    public static IApplicationBuilder UseTraceparentPropagation(this IApplicationBuilder builder)
    {
        return builder.UseMiddleware<TraceparentPropagationMiddleware>();
    }
}