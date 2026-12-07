namespace Mizan.Domain;

/// <summary>Bir iş kuralı çiğnendiğinde atılır; mesajı kullanıcıya gösterilebilir.</summary>
public class DomainException : Exception
{
    public DomainException() { }

    public DomainException(string message) : base(message) { }

    public DomainException(string message, Exception innerException) : base(message, innerException) { }
}
