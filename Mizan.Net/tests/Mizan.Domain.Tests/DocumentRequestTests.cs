using Mizan.Domain.Documents;

namespace Mizan.Domain.Tests;

// Eksik belge isteği: açık → yanıtlandı → kapalı; yanıtsız kapatma iptal, yeniden açma yanıtı siler.
public class DocumentRequestTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 13, 9, 0, 0, TimeSpan.Zero);
    private static readonly Guid CompanyId = Guid.NewGuid();
    private static readonly Guid UserId = Guid.NewGuid();

    private static DocumentRequest Open(string title = "Kasım akaryakıt faturası", string? note = null, DateOnly? due = null) =>
        DocumentRequest.Create(CompanyId, title, note, due, UserId, Now);

    [Fact]
    public void YeniIstekAcikBosNotNullOlur()
    {
        var r = Open("  Kasım kira makbuzu  ", "   ", new DateOnly(2026, 12, 20));
        Assert.Equal("Kasım kira makbuzu", r.Title);
        Assert.Null(r.Note);
        Assert.Equal(new DateOnly(2026, 12, 20), r.Due);
        Assert.Equal(RequestStatus.Open, r.Status);
        Assert.Equal(UserId, r.CreatedBy);
    }

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    public void BaslikZorunlu(string title) =>
        Assert.Throws<DomainException>(() => Open(title));

    [Fact]
    public void UzunBaslikVeNotReddedilir()
    {
        Assert.Throws<DomainException>(() => Open(new string('a', DocumentRequest.TitleMax + 1)));
        Assert.Throws<DomainException>(() => Open(note: new string('a', DocumentRequest.NoteMax + 1)));
        Open(new string('a', DocumentRequest.TitleMax), new string('a', DocumentRequest.NoteMax));
    }

    [Theory]
    [InlineData(1999)]
    [InlineData(2101)]
    public void SonGunAraligiDenetlenir(int year) =>
        Assert.Throws<DomainException>(() => Open(due: new DateOnly(year, 1, 1)));

    [Fact]
    public void YanitBelgeYaDaNotIster()
    {
        var r = Open();
        Assert.Throws<DomainException>(() => r.Answer(null, "  ", UserId, Now));
        Assert.Equal(RequestStatus.Open, r.Status);

        var doc = Guid.NewGuid();
        r.Answer(doc, null, UserId, Now.AddHours(1));
        Assert.Equal(RequestStatus.Answered, r.Status);
        Assert.Equal(doc, r.DocumentId);
        Assert.Null(r.Reply);
        Assert.Equal(Now.AddHours(1), r.AnsweredAt);
    }

    [Fact]
    public void YanitlanmisIstekYenidenYanitlanmaz()
    {
        var r = Open();
        r.Answer(null, "Bu belge yok", UserId, Now);
        Assert.Equal("Bu belge yok", r.Reply);
        Assert.Throws<DomainException>(() => r.Answer(Guid.NewGuid(), null, UserId, Now));
    }

    [Fact]
    public void YanitsizKapatmaIptalYanitliKapatmaTamamlandi()
    {
        var cancelled = Open();
        cancelled.Close(Now);
        Assert.True(cancelled.Cancelled);
        Assert.Equal(RequestStatus.Closed, cancelled.Status);
        Assert.Throws<DomainException>(() => cancelled.Close(Now));
        Assert.Throws<DomainException>(() => cancelled.Answer(null, "geç", UserId, Now));

        var done = Open();
        done.Answer(null, "Yüklendi", UserId, Now);
        done.Close(Now.AddDays(1));
        Assert.False(done.Cancelled);
        Assert.Equal(Now.AddDays(1), done.ClosedAt);
    }

    [Fact]
    public void YenidenAcmaYanitiSilerYalnizYanitlanmistan()
    {
        var r = Open();
        Assert.Throws<DomainException>(r.Reopen);

        r.Answer(Guid.NewGuid(), "Bu mu?", UserId, Now);
        r.Reopen();
        Assert.Equal(RequestStatus.Open, r.Status);
        Assert.Null(r.DocumentId);
        Assert.Null(r.Reply);
        Assert.Null(r.AnsweredBy);
        Assert.Null(r.AnsweredAt);

        r.Close(Now);
        Assert.Throws<DomainException>(r.Reopen);
    }

    [Fact]
    public void BelgeSilininceYalnizBelgeliYanitYenidenAcilir()
    {
        var onlyDoc = Open();
        onlyDoc.Answer(Guid.NewGuid(), null, UserId, Now);
        onlyDoc.DocumentRemoved();
        Assert.Equal((RequestStatus.Open, (Guid?)null, (Guid?)null), (onlyDoc.Status, onlyDoc.DocumentId, onlyDoc.AnsweredBy));

        var withNote = Open();
        withNote.Answer(Guid.NewGuid(), "Ekte", UserId, Now);
        withNote.DocumentRemoved();
        Assert.Equal((RequestStatus.Answered, (Guid?)null, "Ekte"), (withNote.Status, withNote.DocumentId, withNote.Reply));

        var closed = Open();
        closed.Answer(Guid.NewGuid(), null, UserId, Now);
        closed.Close(Now);
        closed.DocumentRemoved();
        Assert.Equal((RequestStatus.Closed, (Guid?)null), (closed.Status, closed.DocumentId));
    }
}
