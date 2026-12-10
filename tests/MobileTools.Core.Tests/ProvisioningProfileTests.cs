namespace MobileTools.Core.Tests;

public sealed class ProvisioningProfileTests
{
    private static readonly DateTimeOffset Expiration = new(2027, 1, 15, 9, 30, 0, TimeSpan.Zero);

    [Fact]
    public void Constructor_AssignsAllProperties()
    {
        var profile = new ProvisioningProfile(
            "Mobile Tools Ad Hoc",
            "Elettrondata S.r.l.",
            "A1B2C3D4E5",
            Expiration,
            ProvisionsAllDevices: false,
            ProvisionedDeviceCount: 3,
            GetTaskAllow: false,
            ApsEnvironment: "production");

        Assert.Equal("Mobile Tools Ad Hoc", profile.Name);
        Assert.Equal("Elettrondata S.r.l.", profile.TeamName);
        Assert.Equal("A1B2C3D4E5", profile.TeamIdentifier);
        Assert.Equal<DateTimeOffset?>(Expiration, profile.ExpirationDate);
        Assert.False(profile.ProvisionsAllDevices);
        Assert.Equal(3, profile.ProvisionedDeviceCount);
        Assert.False(profile.GetTaskAllow);
        Assert.Equal("production", profile.ApsEnvironment);
    }

    [Fact]
    public void Equality_IsBasedOnValues()
    {
        var first = new ProvisioningProfile("Profilo", "Team", "A1B2C3D4E5", Expiration, false, 2, true, "development");
        var second = new ProvisioningProfile("Profilo", "Team", "A1B2C3D4E5", Expiration, false, 2, true, "development");

        Assert.Equal(first, second);
        Assert.Equal(first.GetHashCode(), second.GetHashCode());
    }

    [Fact]
    public void With_ChangesOnlyTheRequestedValue()
    {
        var original = new ProvisioningProfile("Profilo", "Team", "A1B2C3D4E5", Expiration, false, 2, true, "development");

        var changed = original with { ProvisionsAllDevices = true };

        Assert.True(changed.ProvisionsAllDevices);
        Assert.NotEqual(original, changed);
        Assert.Equal(original, changed with { ProvisionsAllDevices = false });
    }

    [Fact]
    public void Constructor_AcceptsMissingOptionalValues()
    {
        var profile = new ProvisioningProfile(null, null, null, null, false, 0, false, null);

        Assert.Null(profile.Name);
        Assert.Null(profile.TeamName);
        Assert.Null(profile.TeamIdentifier);
        Assert.Null(profile.ExpirationDate);
        Assert.Null(profile.ApsEnvironment);
    }
}
