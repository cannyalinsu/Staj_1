using System.Globalization;
using Microsoft.AspNetCore.Identity;

namespace Mizan.Infrastructure.Identity;

/// <summary>Identity hata iletileri Türkçe. Kullanıcı adı e-postadır; ikisi aynı iletiyi verir.</summary>
public sealed class TurkishIdentityErrors : IdentityErrorDescriber
{
    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    public override IdentityError DefaultError() => Error(nameof(DefaultError), "Bir hata oluştu.");
    public override IdentityError DuplicateEmail(string email) => Error(nameof(DuplicateEmail), "Bu e-posta ile kayıtlı bir hesap var.");
    public override IdentityError DuplicateUserName(string userName) => Error(nameof(DuplicateUserName), "Bu e-posta ile kayıtlı bir hesap var.");
    public override IdentityError InvalidEmail(string? email) => Error(nameof(InvalidEmail), "E-posta adresi geçersiz.");
    public override IdentityError InvalidUserName(string? userName) => Error(nameof(InvalidUserName), "E-posta adresi geçersiz.");
    public override IdentityError PasswordTooShort(int length) =>
        Error(nameof(PasswordTooShort), string.Format(Tr, "Şifre en az {0} karakter olmalı.", length));
    public override IdentityError PasswordMismatch() => Error(nameof(PasswordMismatch), "Şifre hatalı.");
    public override IdentityError ConcurrencyFailure() => Error(nameof(ConcurrencyFailure), "Kayıt başka biri tarafından değiştirildi; sayfayı yenileyin.");
    public override IdentityError UserLockoutNotEnabled() => Error(nameof(UserLockoutNotEnabled), "Hesap kilidi bu hesapta açık değil.");

    private static IdentityError Error(string code, string description) => new() { Code = code, Description = description };
}
