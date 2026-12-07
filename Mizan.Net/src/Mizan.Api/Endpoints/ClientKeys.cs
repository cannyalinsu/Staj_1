using System.Net;
using System.Net.Sockets;

namespace Mizan.Api.Endpoints;

/// <summary>Hız sınırı için istemci anahtarı.</summary>
public static class ClientKeys
{
    /// <summary>
    /// IPv4 adresin kendisi; IPv6'da /64 ön eki (bir ağ /64'ün tamamını kullanabildiğinden adres
    /// değiştirerek sınırdan kaçılamasın).
    /// </summary>
    public static string ForAddress(IPAddress? ip)
    {
        if (ip is null) return "bilinmiyor";
        if (ip.IsIPv4MappedToIPv6) ip = ip.MapToIPv4();
        if (ip.AddressFamily != AddressFamily.InterNetworkV6) return ip.ToString();
        var bytes = ip.GetAddressBytes();
        Array.Clear(bytes, 8, 8);
        return new IPAddress(bytes) + "/64";
    }
}
