using CloudNative.CloudEvents;
using Contoso.WebApp.Messaging;

namespace Contoso.WebApp.Resilience;

public class ResilientServiceBusPublisher : IEventPublisher
{
    private readonly IEventPublisher _inner;
    private readonly ResiliencePipeline _pipeline;

    public ResilientServiceBusPublisher(IEventPublisher inner, ResiliencePipeline pipeline)
    {
        _inner = inner;
        _pipeline = pipeline;
    }

    public async Task PublishAsync(CloudEvent cloudEvent, CancellationToken cancellationToken = default)
    {
        await _pipeline.ExecuteAsync(
            static async (state, ct) => await state.inner.PublishAsync(state.cloudEvent, ct),
            (inner: _inner, cloudEvent),
            cancellationToken);
    }
}