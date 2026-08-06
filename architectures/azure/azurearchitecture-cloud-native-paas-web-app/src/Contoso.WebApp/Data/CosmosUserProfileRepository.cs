using Microsoft.Azure.Cosmos;
using System.Net;

namespace Contoso.WebApp.Data;

public class CosmosUserProfileRepository : IUserProfileRepository
{
    private readonly Container _container;

    public CosmosUserProfileRepository(CosmosClient client, string databaseName)
    {
        _container = client.GetContainer(databaseName, "profiles");
    }

    public async Task<UserProfile?> GetByIdAsync(string userId, CancellationToken cancellationToken = default)
    {
        try
        {
            var query = new QueryDefinition(
                "SELECT * FROM c WHERE c.userId = @userId")
                .WithParameter("@userId", userId);

            var iterator = _container.GetItemQueryIterator<UserProfile>(
                query,
                requestOptions: new QueryRequestOptions
                {
                    PartitionKey = new PartitionKey(userId),
                    MaxItemCount = 1
                });

            var response = await iterator.ReadNextAsync(cancellationToken);
            return response.FirstOrDefault();
        }
        catch (CosmosException ex) when (ex.StatusCode == HttpStatusCode.NotFound)
        {
            return null;
        }
    }

    public async Task<UserProfile> CreateAsync(UserProfile profile, CancellationToken cancellationToken = default)
    {
        profile.CreatedAt = DateTime.UtcNow;
        profile.UpdatedAt = DateTime.UtcNow;
        profile.Version = 1;

        var response = await _container.CreateItemAsync(
            profile,
            new PartitionKey(profile.UserId),
            cancellationToken: cancellationToken);

        return response.Resource;
    }

    public async Task<UserProfile> UpdateAsync(UserProfile profile, CancellationToken cancellationToken = default)
    {
        profile.UpdatedAt = DateTime.UtcNow;
        profile.Version++;

        var response = await _container.ReplaceItemAsync(
            profile,
            profile.Id,
            new PartitionKey(profile.UserId),
            requestOptions: new ItemRequestOptions
            {
                IfMatchEtag = null
            },
            cancellationToken: cancellationToken);

        return response.Resource;
    }

    public async Task<bool> DeleteAsync(string userId, string id, CancellationToken cancellationToken = default)
    {
        try
        {
            await _container.DeleteItemAsync<UserProfile>(
                id,
                new PartitionKey(userId),
                cancellationToken: cancellationToken);

            return true;
        }
        catch (CosmosException ex) when (ex.StatusCode == HttpStatusCode.NotFound)
        {
            return false;
        }
    }

    public async Task<IReadOnlyList<UserProfile>> GetBatchAsync(
        IEnumerable<string> userIds,
        CancellationToken cancellationToken = default)
    {
        var tasks = userIds.Select(id => GetByIdAsync(id, cancellationToken));
        var results = await Task.WhenAll(tasks);
        return results.Where(r => r is not null).Select(r => r!).ToList();
    }
}