using System.Text.Json;
using StackExchange.Redis;

namespace Contoso.WebApp.Session;

public class RedisSessionStore
{
    private readonly IConnectionMultiplexer _redis;
    private static readonly TimeSpan DefaultTtl = TimeSpan.FromMinutes(30);

    public RedisSessionStore(IConnectionMultiplexer redis)
    {
        _redis = redis;
    }

    public async Task SetAsync<T>(
        string sessionId, string key, T value, TimeSpan? ttl = null,
        CancellationToken cancellationToken = default)
    {
        var db = _redis.GetDatabase();
        var redisKey = $"session:{sessionId}:{key}";
        var json = JsonSerializer.Serialize(value);
        await db.StringSetAsync(redisKey, json, ttl ?? DefaultTtl);
    }

    public async Task<T?> GetAsync<T>(
        string sessionId, string key,
        CancellationToken cancellationToken = default)
    {
        var db = _redis.GetDatabase();
        var redisKey = $"session:{sessionId}:{key}";
        var json = await db.StringGetAsync(redisKey);
        if (json.IsNullOrEmpty)
            return default;
        return JsonSerializer.Deserialize<T>(json!);
    }

    public async Task RemoveAsync(
        string sessionId, string key,
        CancellationToken cancellationToken = default)
    {
        var db = _redis.GetDatabase();
        var redisKey = $"session:{sessionId}:{key}";
        await db.KeyDeleteAsync(redisKey);
    }

    public async Task RefreshTtlAsync(
        string sessionId, string key, TimeSpan? ttl = null,
        CancellationToken cancellationToken = default)
    {
        var db = _redis.GetDatabase();
        var redisKey = $"session:{sessionId}:{key}";
        await db.KeyExpireAsync(redisKey, ttl ?? DefaultTtl);
    }
}