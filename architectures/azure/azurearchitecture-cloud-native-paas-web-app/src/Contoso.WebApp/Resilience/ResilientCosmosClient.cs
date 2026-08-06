using Contoso.WebApp.Data;
using Microsoft.Azure.Cosmos;

namespace Contoso.WebApp.Resilience;

public class ResilientCosmosClient : ICosmosClientWrapper
{
    private readonly CosmosClient _inner;
    private readonly ResiliencePipeline _pipeline;

    public ResilientCosmosClient(CosmosClient inner, ResiliencePipeline pipeline)
    {
        _inner = inner;
        _pipeline = pipeline;
    }

    public async Task<T> ExecuteReadAsync<T>(
        Func<CosmosClient, Task<T>> operation,
        CancellationToken cancellationToken)
    {
        return await _pipeline.ExecuteAsync(
            static async (state, ct) => await state.operation(state.inner, ct),
            (inner: _inner, operation),
            cancellationToken);
    }

    public async Task<T> ExecuteWriteAsync<T>(
        Func<CosmosClient, Task<T>> operation,
        CancellationToken cancellationToken)
    {
        return await _pipeline.ExecuteAsync(
            static async (state, ct) => await state.operation(state.inner, ct),
            (inner: _inner, operation),
            cancellationToken);
    }

    public CosmosClient InnerClient => _inner;
}