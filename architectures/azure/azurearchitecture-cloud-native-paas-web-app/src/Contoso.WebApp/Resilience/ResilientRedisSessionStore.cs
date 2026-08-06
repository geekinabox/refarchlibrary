using Contoso.WebApp.Session;

namespace Contoso.WebApp.Resilience;

public class ResilientRedisSessionStore
{
    private readonly RedisSessionStore _inner;
    private readonly ResiliencePipeline _pipeline;
    private readonly ILogger<ResilientRedisSessionStore> _logger;

    public ResilientRedisSessionStore(
        RedisSessionStore inner,
        ResiliencePipeline pipeline,
        ILogger<ResilientRedisSessionStore> logger)
    {
        _inner = inner;
        _pipeline = pipeline;
        _logger = logger;
    }

    public async Task SetAsync<T>(
        string sessionId, string key, T value, TimeSpan? ttl = null,
        CancellationToken cancellationToken = default)
    {
        try
        {
            await _pipeline.ExecuteAsync(
                static async (state, ct) => await state.store.SetAsync(state.sessionId, state.key, state.value, state.ttl, ct),
                (store: _inner, sessionId, key, value: (object)value!, ttl),
                cancellationToken);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Redis SetAsync failed for session {SessionId} key {Key}; degrading", sessionId, key);
        }
    }

    public async Task<T?> GetAsync<T>(
        string sessionId, string key,
        CancellationToken cancellationToken = default)
    {
        try
        {
            return await _pipeline.ExecuteAsync(
                static async (state, ct) => await state.store.GetAsync<T>(state.sessionId, state.key, ct),
                (store: _inner, sessionId, key),
                cancellationToken);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Redis GetAsync failed for session {SessionId} key {Key}; degrading", sessionId, key);
            return default;
        }
    }

    public async Task RemoveAsync(
        string sessionId, string key,
        CancellationToken cancellationToken = default)
    {
        try
        {
            await _pipeline.ExecuteAsync(
                static async (state, ct) => await state.store.RemoveAsync(state.sessionId, state.key, ct),
                (store: _inner, sessionId, key),
                cancellationToken);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Redis RemoveAsync failed for session {SessionId} key {Key}; degrading", sessionId, key);
        }
    }

    public async Task RefreshTtlAsync(
        string sessionId, string key, TimeSpan? ttl = null,
        CancellationToken cancellationToken = default)
    {
        try
        {
            await _pipeline.ExecuteAsync(
                static async (state, ct) => await state.store.RefreshTtlAsync(state.sessionId, state.key, state.ttl, ct),
                (store: _inner, sessionId, key, ttl),
                cancellationToken);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Redis RefreshTtlAsync failed for session {SessionId} key {Key}; degrading", sessionId, key);
        }
    }
}