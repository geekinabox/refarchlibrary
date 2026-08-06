using Microsoft.Extensions.Diagnostics.HealthChecks;

namespace Contoso.WebApp.Health;

public class ReadyHealthCheck : IHealthCheck
{
    public Task<HealthCheckResult> CheckHealthAsync(
        HealthCheckContext context,
        CancellationToken cancellationToken = default)
    {
        return Task.FromResult(HealthCheckResult.Healthy("ready"));
    }
}