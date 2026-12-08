using System.Security.Cryptography;
using Roost.Core;

namespace Roost;

/// <summary>DPAPI phạm vi người dùng hiện tại: chỉ tài khoản Windows này giải mã được vault.bin.</summary>
public sealed class DpapiProtector : ISecretProtector
{
    private static readonly byte[] Entropy = "io.github.letoan1.roost.vault"u8.ToArray();

    public byte[] Protect(byte[] plain) => ProtectedData.Protect(plain, Entropy, DataProtectionScope.CurrentUser);
    public byte[] Unprotect(byte[] cipher) => ProtectedData.Unprotect(cipher, Entropy, DataProtectionScope.CurrentUser);
}
