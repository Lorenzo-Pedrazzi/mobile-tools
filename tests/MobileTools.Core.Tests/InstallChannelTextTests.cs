namespace MobileTools.Core.Tests;

public sealed class InstallChannelTextTests
{
    public static TheoryData<InstallChannel> AllChannels()
    {
        var data = new TheoryData<InstallChannel>();
        foreach (var channel in Enum.GetValues<InstallChannel>())
        {
            data.Add(channel);
        }

        return data;
    }

    [Theory]
    [MemberData(nameof(AllChannels))]
    public void Title_EveryChannel_IsNotBlank(InstallChannel channel)
    {
        Assert.False(string.IsNullOrWhiteSpace(InstallChannelText.Title(channel)));
    }

    [Theory]
    [MemberData(nameof(AllChannels))]
    public void Description_EveryChannel_IsAFormalSentence(InstallChannel channel)
    {
        var description = InstallChannelText.Description(channel);

        Assert.False(string.IsNullOrWhiteSpace(description));
        Assert.True(char.IsUpper(description[0]));
        Assert.EndsWith(".", description, StringComparison.Ordinal);
        Assert.Equal(description.Trim(), description);
    }

    [Theory]
    [MemberData(nameof(AllChannels))]
    public void Title_EveryChannel_IsSingleLineWithoutSurroundingSpaces(InstallChannel channel)
    {
        var title = InstallChannelText.Title(channel);

        Assert.Equal(title.Trim(), title);
        Assert.DoesNotContain("\n", title, StringComparison.Ordinal);
    }

    [Fact]
    public void Title_IsDifferentForEveryChannel()
    {
        var titles = Enum.GetValues<InstallChannel>().Select(InstallChannelText.Title).ToArray();

        Assert.Distinct(titles);
    }

    [Fact]
    public void Description_IsDifferentForEveryChannel()
    {
        var descriptions = Enum.GetValues<InstallChannel>().Select(InstallChannelText.Description).ToArray();

        Assert.Distinct(descriptions);
    }

    [Fact]
    public void Description_DiffersFromTitle()
    {
        foreach (var channel in Enum.GetValues<InstallChannel>())
        {
            Assert.NotEqual(InstallChannelText.Title(channel), InstallChannelText.Description(channel));
        }
    }

    [Theory]
    [InlineData(InstallChannel.Unknown, "Canale non determinato")]
    [InlineData(InstallChannel.GooglePlay, "Google Play")]
    [InlineData(InstallChannel.AmazonAppstore, "Amazon Appstore")]
    [InlineData(InstallChannel.SamsungGalaxyStore, "Samsung Galaxy Store")]
    [InlineData(InstallChannel.HuaweiAppGallery, "Huawei AppGallery")]
    [InlineData(InstallChannel.OtherStore, "Altro store o sistema di gestione")]
    [InlineData(InstallChannel.PackageInstaller, "Installazione manuale da file APK")]
    [InlineData(InstallChannel.AdbShell, "Installazione tramite ADB (sviluppo)")]
    [InlineData(InstallChannel.AppStore, "App Store")]
    [InlineData(InstallChannel.TestFlight, "TestFlight")]
    [InlineData(InstallChannel.AdHoc, "Distribuzione Ad Hoc")]
    [InlineData(InstallChannel.Enterprise, "Distribuzione aziendale (Enterprise)")]
    [InlineData(InstallChannel.Development, "Profilo di sviluppo")]
    [InlineData(InstallChannel.Simulator, "Simulatore iOS")]
    [InlineData(InstallChannel.WindowsLocal, "Esecuzione locale su Windows")]
    public void Title_MatchesContract(InstallChannel channel, string expected)
    {
        Assert.Equal(expected, InstallChannelText.Title(channel));
    }

    [Fact]
    public void Title_UndefinedValue_FallsBackToUnknown()
    {
        var undefined = (InstallChannel)999;

        Assert.Equal(InstallChannelText.Title(InstallChannel.Unknown), InstallChannelText.Title(undefined));
        Assert.Equal(InstallChannelText.Description(InstallChannel.Unknown), InstallChannelText.Description(undefined));
    }
}
