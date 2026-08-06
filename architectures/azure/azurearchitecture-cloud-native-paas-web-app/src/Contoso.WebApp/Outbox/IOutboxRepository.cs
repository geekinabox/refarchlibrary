using Contoso.WebApp.Outbox;

namespace Contoso.WebApp.Outbox;

public interface IOutboxRepository
{
    Task AppendAsync(OutboxRecord record, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<OutboxRecord>> GetPendingAsync(int batchSize = 10, CancellationToken cancellationToken = default);
    Task MarkPublishedAsync(string id, CancellationToken cancellationToken = default);
    Task MarkFailedAsync(string id, CancellationToken cancellationToken = default);
}