namespace MobileTools.Core.Tests;

public sealed class DiagnosticSnapshotTests
{
    private static readonly DateTimeOffset GeneratedAt = new(2026, 12, 10, 9, 46, 0, TimeSpan.FromHours(1));

    [Fact]
    public void Constructor_AssignsAllProperties()
    {
        var build = BuildIdentity.Create("1.0.0", "42", "abc1234");
        var profile = new ProvisioningProfile("Profilo", "Team", "A1B2C3D4E5", null, false, 2, false, "production");

        var snapshot = new DiagnosticSnapshot(
            "Mobile Tools",
            "it.elettrondata.mobiletools",
            build,
            InstallChannel.AdHoc,
            null,
            "iOS",
            "18.2",
            "Apple",
            "iPhone 16",
            "Fisico",
            "Telefono",
            GeneratedAt,
            profile);

        Assert.Equal("Mobile Tools", snapshot.AppName);
        Assert.Equal("it.elettrondata.mobiletools", snapshot.PackageId);
        Assert.Same(build, snapshot.Build);
        Assert.Equal(InstallChannel.AdHoc, snapshot.Channel);
        Assert.Null(snapshot.InstallerPackage);
        Assert.Equal("iOS", snapshot.Platform);
        Assert.Equal("18.2", snapshot.OsVersion);
        Assert.Equal("Apple", snapshot.Manufacturer);
        Assert.Equal("iPhone 16", snapshot.Model);
        Assert.Equal("Fisico", snapshot.DeviceType);
        Assert.Equal("Telefono", snapshot.Idiom);
        Assert.Equal(GeneratedAt, snapshot.GeneratedAt);
        Assert.Same(profile, snapshot.Profile);
    }

    [Fact]
    public void Equality_IsBasedOnValues()
    {
        Assert.Equal(Create(), Create());
    }

    [Fact]
    public void With_ProducesADifferentSnapshot()
    {
        var original = Create();

        var changed = original with { Channel = InstallChannel.GooglePlay, InstallerPackage = "com.android.vending" };

        Assert.NotEqual(original, changed);
        Assert.Equal(InstallChannel.PackageInstaller, original.Channel);
        Assert.Equal(InstallChannel.GooglePlay, changed.Channel);
        Assert.Equal(original.Build, changed.Build);
    }

    private static DiagnosticSnapshot Create() => new(
        "Mobile Tools",
        "it.elettrondata.mobiletools",
        BuildIdentity.Create("1.0.0", "42", "abc1234"),
        InstallChannel.PackageInstaller,
        "com.google.android.packageinstaller",
        "Android",
        "15",
        "Google",
        "Pixel 9",
        "Fisico",
        "Telefono",
        GeneratedAt,
        null);
}
