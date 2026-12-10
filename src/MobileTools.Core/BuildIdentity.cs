namespace MobileTools.Core;

public sealed record BuildIdentity(string Version, string BuildNumber, string? Commit)
{
    private const string NotAvailable = "non disponibile";
    private const int ShortCommitLength = 7;
    private const int MaximumCommitLength = 40;

    public string? ShortCommit => string.IsNullOrWhiteSpace(Commit)
        ? null
        : Commit.Length <= ShortCommitLength ? Commit : Commit[..ShortCommitLength];

    public static BuildIdentity Create(string? version, string? buildNumber, string? commit)
        => new(NormalizeText(version), NormalizeText(buildNumber), NormalizeCommit(commit));

    public string Describe() => ShortCommit is { } shortCommit
        ? $"{Version} (build {BuildNumber}, commit {shortCommit})"
        : $"{Version} (build {BuildNumber})";

    private static string NormalizeText(string? value)
        => string.IsNullOrWhiteSpace(value) ? NotAvailable : value.Trim();

    private static string? NormalizeCommit(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return null;
        }

        var candidate = value.Trim();
        if (candidate.Length < ShortCommitLength || candidate.Length > MaximumCommitLength)
        {
            return null;
        }

        foreach (var character in candidate)
        {
            if (!char.IsAsciiHexDigit(character))
            {
                return null;
            }
        }

        return candidate.ToLowerInvariant();
    }
}
