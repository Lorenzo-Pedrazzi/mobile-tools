namespace MobileTools.Core.Tests;

public sealed class AppleInstallSourceClassifierTests
{
    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("receipt")]
    [InlineData("sandboxReceipt")]
    public void Classify_Simulator_AlwaysReturnsSimulator(string? receiptFileName)
    {
        Assert.Equal(InstallChannel.Simulator, AppleInstallSourceClassifier.Classify(true, receiptFileName, null));
        Assert.Equal(InstallChannel.Simulator, AppleInstallSourceClassifier.Classify(true, receiptFileName, Profile(true, true, 10)));
        Assert.Equal(InstallChannel.Simulator, AppleInstallSourceClassifier.Classify(true, receiptFileName, Profile(false, false, 0)));
    }

    [Theory]
    [InlineData(true, false, 0, InstallChannel.Enterprise)]
    [InlineData(true, true, 0, InstallChannel.Enterprise)]
    [InlineData(true, false, 5, InstallChannel.Enterprise)]
    [InlineData(true, true, 5, InstallChannel.Enterprise)]
    [InlineData(false, true, 0, InstallChannel.Development)]
    [InlineData(false, true, 3, InstallChannel.Development)]
    [InlineData(false, false, 1, InstallChannel.AdHoc)]
    [InlineData(false, false, 100, InstallChannel.AdHoc)]
    [InlineData(false, false, 0, InstallChannel.Unknown)]
    [InlineData(false, false, -1, InstallChannel.Unknown)]
    public void Classify_WithProfile_FollowsProfilePrecedence(bool provisionsAllDevices, bool getTaskAllow, int deviceCount, InstallChannel expected)
    {
        var profile = Profile(provisionsAllDevices, getTaskAllow, deviceCount);

        Assert.Equal(expected, AppleInstallSourceClassifier.Classify(false, null, profile));
        Assert.Equal(expected, AppleInstallSourceClassifier.Classify(false, "receipt", profile));
        Assert.Equal(expected, AppleInstallSourceClassifier.Classify(false, "sandboxReceipt", profile));
    }

    [Theory]
    [InlineData("sandboxReceipt", InstallChannel.TestFlight)]
    [InlineData("SANDBOXRECEIPT", InstallChannel.TestFlight)]
    [InlineData(" sandboxReceipt ", InstallChannel.TestFlight)]
    [InlineData("receipt", InstallChannel.AppStore)]
    [InlineData("sandboxReceipt.bak", InstallChannel.AppStore)]
    [InlineData("", InstallChannel.AppStore)]
    [InlineData("   ", InstallChannel.AppStore)]
    [InlineData(null, InstallChannel.AppStore)]
    public void Classify_WithoutProfile_UsesReceiptFileName(string? receiptFileName, InstallChannel expected)
    {
        Assert.Equal(expected, AppleInstallSourceClassifier.Classify(false, receiptFileName, null));
    }

    [Fact]
    public void Classify_AllCombinations_FollowContractRules()
    {
        bool[] flags = [false, true];
        string?[] receipts = [null, "", "receipt", "sandboxReceipt"];
        int[] deviceCounts = [0, 1, 25];

        foreach (var isSimulator in flags)
        {
            foreach (var receipt in receipts)
            {
                Assert.Equal(Expected(isSimulator, receipt, null), AppleInstallSourceClassifier.Classify(isSimulator, receipt, null));

                foreach (var provisionsAllDevices in flags)
                {
                    foreach (var getTaskAllow in flags)
                    {
                        foreach (var deviceCount in deviceCounts)
                        {
                            var profile = Profile(provisionsAllDevices, getTaskAllow, deviceCount);
                            Assert.Equal(Expected(isSimulator, receipt, profile), AppleInstallSourceClassifier.Classify(isSimulator, receipt, profile));
                        }
                    }
                }
            }
        }
    }

    private static InstallChannel Expected(bool isSimulator, string? receipt, ProvisioningProfile? profile)
    {
        if (isSimulator)
        {
            return InstallChannel.Simulator;
        }

        if (profile is null)
        {
            return receipt == "sandboxReceipt" ? InstallChannel.TestFlight : InstallChannel.AppStore;
        }

        if (profile.ProvisionsAllDevices)
        {
            return InstallChannel.Enterprise;
        }

        if (profile.GetTaskAllow)
        {
            return InstallChannel.Development;
        }

        return profile.ProvisionedDeviceCount > 0 ? InstallChannel.AdHoc : InstallChannel.Unknown;
    }

    private static ProvisioningProfile Profile(bool provisionsAllDevices, bool getTaskAllow, int deviceCount)
        => new(
            "Profilo di prova",
            "Elettrondata S.r.l.",
            "A1B2C3D4E5",
            new DateTimeOffset(2027, 1, 15, 9, 30, 0, TimeSpan.Zero),
            provisionsAllDevices,
            deviceCount,
            getTaskAllow,
            null);
}
