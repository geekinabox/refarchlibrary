using Contoso.WebApp.Data;

namespace Contoso.WebApp.Data;

public interface IUserProfileRepository
{
    Task<UserProfile?> GetByIdAsync(string userId, CancellationToken cancellationToken = default);
    Task<UserProfile> CreateAsync(UserProfile profile, CancellationToken cancellationToken = default);
    Task<UserProfile> UpdateAsync(UserProfile profile, CancellationToken cancellationToken = default);
    Task<bool> DeleteAsync(string userId, string id, CancellationToken cancellationToken = default);
}