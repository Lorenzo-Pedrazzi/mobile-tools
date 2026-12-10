namespace MobileTools.Core.Tests;

public sealed class InstallChannelTests
{
    [Fact]
    public void Default_IsUnknown()
    {
        Assert.Equal(InstallChannel.Unknown, default(InstallChannel));
    }

    [Fact]
    public void Values_FollowContractOrder()
    {
        InstallChannel[] expected =
        [
            InstallChannel.Unknown,
            InstallChannel.GooglePlay,
            InstallChannel.AmazonAppstore,
            InstallChannel.SamsungGalaxyStore,
            InstallChannel.HuaweiAppGallery,
            InstallChannel.OtherStore,
            InstallChannel.PackageInstaller,
            InstallChannel.AdbShell,
            InstallChannel.AppStore,
            InstallChannel.TestFlight,
            InstallChannel.AdHoc,
            InstallChannel.Enterprise,
            InstallChannel.Development,
            InstallChannel.Simulator,
            InstallChannel.WindowsLocal,
        ];

        Assert.Equal(expected, Enum.GetValues<InstallChannel>());
    }

    [Fact]
    public void Values_AreContiguousFromZero()
    {
        var values = Enum.GetValues<InstallChannel>().Select(channel => (int)channel).ToArray();

        Assert.Equal(Enumerable.Range(0, values.Length), values);
    }
}
