namespace MobileTools.Core.Tests;

public sealed class BuildIdentityTests
{
    private const string NotAvailable = "non disponibile";
    private const string FullCommit = "0123456789abcdef0123456789abcdef01234567";

    [Theory]
    [InlineData("abc1234", "abc1234", "abc1234")]
    [InlineData("abc12345", "abc12345", "abc1234")]
    [InlineData(FullCommit, FullCommit, "0123456")]
    [InlineData("ABCDEF0123", "abcdef0123", "abcdef0")]
    [InlineData("AbCdEf0", "abcdef0", "abcdef0")]
    [InlineData("  abc1234def  ", "abc1234def", "abc1234")]
    [InlineData("\tFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF\n", "ffffffffffffffffffffffffffffffffffffffff", "fffffff")]
    public void Create_ValidCommit_IsNormalizedToLowercase(string commit, string expectedCommit, string expectedShortCommit)
    {
        var identity = BuildIdentity.Create("1.0.0", "42", commit);

        Assert.Equal(expectedCommit, identity.Commit);
        Assert.Equal(expectedShortCommit, identity.ShortCommit);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("   ")]
    [InlineData("abc123")]
    [InlineData("a")]
    [InlineData(FullCommit + "8")]
    [InlineData("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef")]
    [InlineData("abc123g")]
    [InlineData("xyz1234")]
    [InlineData("abc 1234")]
    [InlineData("abc-1234")]
    [InlineData("0x1234567")]
    [InlineData("abc1234١")]
    [InlineData("ａｂｃ１２３４")]
    public void Create_InvalidCommit_IsDiscarded(string? commit)
    {
        var identity = BuildIdentity.Create("1.0.0", "42", commit);

        Assert.Null(identity.Commit);
        Assert.Null(identity.ShortCommit);
    }

    [Theory]
    [InlineData(null, NotAvailable)]
    [InlineData("", NotAvailable)]
    [InlineData("   ", NotAvailable)]
    [InlineData("1.0.0", "1.0.0")]
    [InlineData(" 2.3.4 ", "2.3.4")]
    public void Create_Version_IsNormalized(string? version, string expected)
    {
        var identity = BuildIdentity.Create(version, "42", null);

        Assert.Equal(expected, identity.Version);
    }

    [Theory]
    [InlineData(null, NotAvailable)]
    [InlineData("", NotAvailable)]
    [InlineData("\t", NotAvailable)]
    [InlineData("42", "42")]
    [InlineData(" 1057 ", "1057")]
    public void Create_BuildNumber_IsNormalized(string? buildNumber, string expected)
    {
        var identity = BuildIdentity.Create("1.0.0", buildNumber, null);

        Assert.Equal(expected, identity.BuildNumber);
    }

    [Fact]
    public void Describe_WithCommit_IncludesShortCommit()
    {
        var identity = BuildIdentity.Create("1.0.0", "42", "abc1234def5678");

        Assert.Equal("1.0.0 (build 42, commit abc1234)", identity.Describe());
    }

    [Fact]
    public void Describe_WithoutCommit_OmitsCommit()
    {
        var identity = BuildIdentity.Create("1.0.0", "42", null);

        Assert.Equal("1.0.0 (build 42)", identity.Describe());
    }

    [Fact]
    public void Describe_WithInvalidCommit_OmitsCommit()
    {
        var identity = BuildIdentity.Create("1.0.0", "42", "non-valido");

        Assert.Equal("1.0.0 (build 42)", identity.Describe());
    }

    [Fact]
    public void Describe_WithoutAnyValue_ReportsUnavailability()
    {
        var identity = BuildIdentity.Create(null, null, null);

        Assert.Equal("non disponibile (build non disponibile)", identity.Describe());
    }

    [Fact]
    public void Describe_WithFullCommit_UsesTheFirstSevenCharacters()
    {
        var identity = BuildIdentity.Create("2.1.0", "1057", FullCommit);

        Assert.Equal("2.1.0 (build 1057, commit 0123456)", identity.Describe());
    }

    [Fact]
    public void ShortCommit_OnDirectlyConstructedShortValue_ReturnsTheValue()
    {
        var identity = new BuildIdentity("1.0.0", "42", "abc");

        Assert.Equal("abc", identity.ShortCommit);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("  ")]
    public void ShortCommit_OnDirectlyConstructedEmptyValue_IsNull(string? commit)
    {
        var identity = new BuildIdentity("1.0.0", "42", commit);

        Assert.Null(identity.ShortCommit);
    }

    [Fact]
    public void Create_SameInputs_ProduceEqualIdentities()
    {
        var first = BuildIdentity.Create("1.0.0", "42", "ABC1234");
        var second = BuildIdentity.Create(" 1.0.0 ", "42", "abc1234");

        Assert.Equal(first, second);
    }
}
