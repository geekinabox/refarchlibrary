using Microsoft.Azure.Cosmos;

namespace Contoso.WebApp.Data;

public interface ICosmosClientWrapper
{
    Task<T> ExecuteReadAsync<T>(Func<CosmosClient, Task<T>> operation, CancellationToken cancellationToken);
    Task<T> ExecuteWriteAsync<T>(Func<CosmosClient, Task<T>> operation, CancellationToken cancellationToken);
    CosmosClient InnerClient { get; }
}