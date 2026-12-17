using Microsoft.EntityFrameworkCore;
using Mizan.Domain;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Infrastructure.Offices;

public sealed record TaskRow(Guid Id, Guid OfficeId, string Title, string Note, DateOnly? Due, Guid? CompanyId, string? CompanyName,
    Guid? AssigneeId, string? AssigneeName, DateTimeOffset? DoneAt, bool CanEdit, uint Version);

public sealed record TaskInput(string? Title, string? Note, DateOnly? Due, Guid? CompanyId, Guid? AssigneeId);

public sealed record TaskChoice(Guid Id, string Name);

/// <summary>İş formunun seçenekleri: kişinin iş açabildiği büro, oradaki firmalar ve sorumlu olabilecekler.</summary>
public sealed record TaskOffice(Guid Id, string Name, bool IsOwner, IReadOnlyList<TaskChoice> Companies, IReadOnlyList<TaskChoice> People);

public enum TaskFilter { Open, Mine, Done }

public sealed class TaskNotFoundException() : Exception("İş bulunamadı.");

/// <summary>
/// Büro içi işler. Büro sahibi bürodaki bütün işleri görür, açar, atar, siler. Çalışan yalnız kendisine atananları
/// görür ve tamamlar; kendine, atandığı firma için iş açar ve yalnız kendi açıp kendine atadığını değiştirir/siler.
/// Mükellef iş görmez. Görülemeyen iş <see cref="TaskNotFoundException"/> (404). Sürüm (xmin) eskiyse reddedilir.
/// </summary>
public sealed class TaskService(MizanDbContext db, TimeProvider clock)
{
    public const int MaxList = 500;
    private const string Conflict = "Bu iş az önce başka biri tarafından değiştirildi; sayfayı yenileyip tekrar deneyin.";

    private IQueryable<OfficeTask> Visible(Guid userId) => db.OfficeTasks.Where(t =>
        db.Offices.Any(o => o.Id == t.OfficeId && o.Members.Any(m => m.UserId == userId
            && (m.Role == OfficeRole.Owner || t.AssigneeId == userId))));

    public async Task<IReadOnlyList<TaskRow>> ListAsync(Guid userId, TaskFilter filter, CancellationToken ct)
    {
        var q = Visible(userId).AsNoTracking();
        q = filter switch
        {
            TaskFilter.Done => q.Where(t => t.DoneAt != null).OrderByDescending(t => t.DoneAt),
            TaskFilter.Mine => q.Where(t => t.DoneAt == null && t.AssigneeId == userId).OrderBy(t => t.Due == null).ThenBy(t => t.Due).ThenBy(t => t.CreatedAt),
            _ => q.Where(t => t.DoneAt == null).OrderBy(t => t.Due == null).ThenBy(t => t.Due).ThenBy(t => t.CreatedAt),
        };
        return await ProjectAsync(q.Take(MaxList), userId, ct).ConfigureAwait(false);
    }

    public async Task<TaskRow?> GetAsync(Guid userId, Guid taskId, CancellationToken ct) =>
        (await ProjectAsync(Visible(userId).AsNoTracking().Where(t => t.Id == taskId), userId, ct).ConfigureAwait(false)).SingleOrDefault();

    private async Task<IReadOnlyList<TaskRow>> ProjectAsync(IQueryable<OfficeTask> q, Guid userId, CancellationToken ct)
    {
        var owners = db.Offices.Where(o => o.Members.Any(m => m.UserId == userId && m.Role == OfficeRole.Owner)).Select(o => o.Id);
        var rows = await q.Select(t => new
        {
            Task = t,
            Version = EF.Property<uint>(t, "Version"),
            CompanyName = db.Companies.Where(c => c.Id == t.CompanyId).Select(c => c.Name).FirstOrDefault(),
            AssigneeName = db.Users.Where(u => u.Id == t.AssigneeId).Select(u => u.DisplayName).FirstOrDefault(),
            Owner = owners.Contains(t.OfficeId),
        }).ToListAsync(ct).ConfigureAwait(false);
        return [.. rows.Select(r => new TaskRow(r.Task.Id, r.Task.OfficeId, r.Task.Title, r.Task.Note, r.Task.Due, r.Task.CompanyId,
            r.CompanyName, r.Task.AssigneeId, r.AssigneeName, r.Task.DoneAt,
            r.Owner || (r.Task.CreatedBy == userId && r.Task.AssigneeId == userId), r.Version))];
    }

    /// <summary>Kişinin iş açabildiği bürolar: sahipse bütün firmalar ve üyeler, çalışansa atandığı firmalar ve kendisi.</summary>
    public async Task<IReadOnlyList<TaskOffice>> OfficesAsync(Guid userId, CancellationToken ct)
    {
        var offices = await db.Offices.AsNoTracking()
            .Where(o => o.Members.Any(m => m.UserId == userId))
            .OrderBy(o => o.Name)
            .Select(o => new
            {
                o.Id, o.Name,
                IsOwner = o.Members.Any(m => m.UserId == userId && m.Role == OfficeRole.Owner),
                Members = o.Members.Select(m => m.UserId).ToList(),
            })
            .ToListAsync(ct).ConfigureAwait(false);
        var result = new List<TaskOffice>();
        foreach (var o in offices)
        {
            var companies = await db.Companies.AsNoTracking()
                .Where(c => c.OfficeId == o.Id && (o.IsOwner || c.Assignments.Any(a => a.UserId == userId)))
                .OrderBy(c => c.Name).Take(FilingService.MaxCompanies)
                .Select(c => new TaskChoice(c.Id, c.Name)).ToListAsync(ct).ConfigureAwait(false);
            var peopleIds = o.IsOwner ? o.Members : [userId];
            var people = await db.Users.AsNoTracking().Where(u => peopleIds.Contains(u.Id)).OrderBy(u => u.DisplayName)
                .Select(u => new TaskChoice(u.Id, u.DisplayName)).ToListAsync(ct).ConfigureAwait(false);
            result.Add(new TaskOffice(o.Id, o.Name, o.IsOwner, companies, people));
        }
        return result;
    }

    /// <summary>Yeni iş; kimliğini döndürür.</summary>
    public async Task<Guid> CreateAsync(Guid userId, Guid officeId, TaskInput input, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(input);
        var office = (await OfficesAsync(userId, ct).ConfigureAwait(false)).FirstOrDefault(o => o.Id == officeId)
            ?? throw new TaskNotFoundException();
        Check(office, input, userId);
        if (await db.OfficeTasks.CountAsync(t => t.OfficeId == officeId && t.DoneAt == null, ct).ConfigureAwait(false) >= OfficeTask.MaxOpen)
            throw new DomainException($"Büroda en çok {OfficeTask.MaxOpen} açık iş olabilir.");
        var task = OfficeTask.Create(officeId, userId, clock.GetUtcNow());
        task.Edit(input.Title, input.Note, input.Due, input.CompanyId, input.AssigneeId);
        db.OfficeTasks.Add(task);
        await db.SaveChangesAsync(ct).ConfigureAwait(false);
        return task.Id;
    }

    public async Task UpdateAsync(Guid userId, Guid taskId, TaskInput input, uint version, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(input);
        var (task, office) = await EditableAsync(userId, taskId, version, ct).ConfigureAwait(false);
        Check(office, input, userId);
        task.Edit(input.Title, input.Note, input.Due, input.CompanyId, input.AssigneeId);
        await SaveAsync(ct).ConfigureAwait(false);
    }

    public async Task DeleteAsync(Guid userId, Guid taskId, uint version, CancellationToken ct)
    {
        var (task, _) = await EditableAsync(userId, taskId, version, ct).ConfigureAwait(false);
        db.OfficeTasks.Remove(task);
        await SaveAsync(ct).ConfigureAwait(false);
    }

    /// <summary>Tamamlar ya da yeniden açar: büro sahibi ya da sorumlu.</summary>
    public async Task SetDoneAsync(Guid userId, Guid taskId, bool done, uint version, CancellationToken ct)
    {
        var task = await Visible(userId).SingleOrDefaultAsync(t => t.Id == taskId, ct).ConfigureAwait(false) ?? throw new TaskNotFoundException();
        db.Entry(task).Property<uint>("Version").OriginalValue = version;
        if (done) task.Complete(userId, clock.GetUtcNow());
        else task.Reopen();
        await SaveAsync(ct).ConfigureAwait(false);
    }

    /// <summary>Kişiye atanmış açık işler ve bunların süresi geçenleri (masa için).</summary>
    public async Task<(int Open, int Overdue)> MineAsync(Guid userId, DateOnly today, CancellationToken ct)
    {
        var mine = Visible(userId).Where(t => t.DoneAt == null && t.AssigneeId == userId);
        return (await mine.CountAsync(ct).ConfigureAwait(false), await mine.CountAsync(t => t.Due < today, ct).ConfigureAwait(false));
    }

    private async Task<(OfficeTask Task, TaskOffice Office)> EditableAsync(Guid userId, Guid taskId, uint version, CancellationToken ct)
    {
        var task = await Visible(userId).SingleOrDefaultAsync(t => t.Id == taskId, ct).ConfigureAwait(false) ?? throw new TaskNotFoundException();
        var office = (await OfficesAsync(userId, ct).ConfigureAwait(false)).First(o => o.Id == task.OfficeId);
        if (!office.IsOwner && !(task.CreatedBy == userId && task.AssigneeId == userId))
            throw new DomainException("Bu işi yalnız büro sahibi değiştirebilir.");
        db.Entry(task).Property<uint>("Version").OriginalValue = version;
        return (task, office);
    }

    /// <summary>Firma bürodan (çalışanda atandığı firmalardan), sorumlu büro üyesi (çalışanda kendisi) olmalı.</summary>
    private static void Check(TaskOffice office, TaskInput input, Guid userId)
    {
        if (input.CompanyId is { } c && office.Companies.All(x => x.Id != c)) throw new DomainException("Firma bu büroda değil.");
        if (input.AssigneeId is { } a && office.People.All(x => x.Id != a)) throw new DomainException("Sorumlu bu büronun üyesi değil.");
        if (!office.IsOwner && input.AssigneeId != userId) throw new DomainException("Çalışan yalnız kendine iş açabilir.");
    }

    private async Task SaveAsync(CancellationToken ct)
    {
        try
        {
            await db.SaveChangesAsync(ct).ConfigureAwait(false);
        }
        catch (DbUpdateConcurrencyException)
        {
            throw new DomainException(Conflict);
        }
    }
}
