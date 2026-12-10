using System.Text;

namespace MobileTools.Core.Tests;

public sealed class ProvisioningProfileReaderTests
{
    private const string CompletePlist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>AppIDName</key>
            <string>Mobile Tools</string>
            <key>ApplicationIdentifierPrefix</key>
            <array>
                <string>A1B2C3D4E5</string>
            </array>
            <key>CreationDate</key>
            <date>2026-01-15T09:30:00Z</date>
            <key>Platform</key>
            <array>
                <string>iOS</string>
            </array>
            <key>Entitlements</key>
            <dict>
                <key>application-identifier</key>
                <string>A1B2C3D4E5.it.elettrondata.mobiletools</string>
                <key>get-task-allow</key>
                <true/>
                <key>aps-environment</key>
                <string>development</string>
                <key>com.apple.developer.team-identifier</key>
                <string>A1B2C3D4E5</string>
            </dict>
            <key>ExpirationDate</key>
            <date>2027-01-15T09:30:00Z</date>
            <key>Name</key>
            <string>Mobile Tools Sviluppo</string>
            <key>ProvisionedDevices</key>
            <array>
                <string>00008110-000A1B2C3D4E5F60</string>
                <string>00008120-001122334455667A</string>
                <string>00008030-0009AABBCCDDEEFF</string>
            </array>
            <key>ProvisionsAllDevices</key>
            <false/>
            <key>TeamIdentifier</key>
            <array>
                <string>A1B2C3D4E5</string>
                <string>F6G7H8I9J0</string>
            </array>
            <key>TeamName</key>
            <string>Elettrondata S.r.l.</string>
            <key>TimeToLive</key>
            <integer>365</integer>
            <key>UUID</key>
            <string>3F2504E0-4F89-41D3-9A0C-0305E82C3301</string>
            <key>Version</key>
            <integer>1</integer>
        </dict>
        </plist>
        """;

    private const string MinimalPlist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0">
        <dict>
            <key>Name</key>
            <string>Profilo minimo</string>
        </dict>
        </plist>
        """;

    private const string EmptyArraysPlist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0">
        <dict>
            <key>Name</key>
            <string>Profilo con array vuoti</string>
            <key>ProvisionedDevices</key>
            <array/>
            <key>TeamIdentifier</key>
            <array></array>
            <key>Entitlements</key>
            <dict/>
        </dict>
        </plist>
        """;

    private const string EnterprisePlist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Name</key>
            <string>Mobile Tools Enterprise</string>
            <key>ProvisionsAllDevices</key>
            <true/>
            <key>TeamIdentifier</key>
            <array>
                <string>Z9Y8X7W6V5</string>
            </array>
            <key>Entitlements</key>
            <dict>
                <key>get-task-allow</key>
                <false/>
                <key>aps-environment</key>
                <string>production</string>
            </dict>
        </dict>
        </plist>
        """;

    private static readonly byte[] CmsPrefix =
    [
        0x30, 0x82, 0x2B, 0x5C, 0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02, 0xA0,
        0x82, 0x2B, 0x4D, 0x30, 0x82, 0x2B, 0x49, 0x02, 0x01, 0x01, 0x31, 0x0B, 0x30, 0x09, 0x06, 0x05,
        0x2B, 0x0E, 0x03, 0x02, 0x1A, 0x05, 0x00, 0x30, 0x82, 0x0F, 0x00, 0x06, 0x09, 0x2A, 0x86, 0x48,
        0x86, 0xF7, 0x0D, 0x01, 0x07, 0x01, 0xA0, 0x82, 0x0E, 0xF1, 0x04, 0x82, 0x0E, 0xED, 0x00, 0xFF,
    ];

    private static readonly byte[] CmsSuffix =
    [
        0xA0, 0x82, 0x0C, 0x8A, 0x30, 0x82, 0x04, 0x44, 0x30, 0x82, 0x03, 0x2C, 0xA0, 0x03, 0x02, 0x01,
        0x02, 0x02, 0x08, 0x3C, 0x2F, 0x00, 0x3C, 0x70, 0x6C, 0x69, 0x73, 0x74, 0x00, 0xFE, 0x7F, 0x00,
    ];

    [Fact]
    public void TryParsePlist_CompletePlist_ReadsAllValues()
    {
        var profile = ProvisioningProfileReader.TryParsePlist(CompletePlist);

        Assert.NotNull(profile);
        Assert.Equal("Mobile Tools Sviluppo", profile.Name);
        Assert.Equal("Elettrondata S.r.l.", profile.TeamName);
        Assert.Equal("A1B2C3D4E5", profile.TeamIdentifier);
        Assert.Equal<DateTimeOffset?>(new DateTimeOffset(2027, 1, 15, 9, 30, 0, TimeSpan.Zero), profile.ExpirationDate);
        Assert.False(profile.ProvisionsAllDevices);
        Assert.Equal(3, profile.ProvisionedDeviceCount);
        Assert.True(profile.GetTaskAllow);
        Assert.Equal("development", profile.ApsEnvironment);
    }

    [Fact]
    public void TryParsePlist_DoctypePresent_IsParsedWithoutExternalResolution()
    {
        var profile = ProvisioningProfileReader.TryParsePlist(EnterprisePlist);

        Assert.NotNull(profile);
        Assert.Equal("Mobile Tools Enterprise", profile.Name);
        Assert.True(profile.ProvisionsAllDevices);
        Assert.Equal(0, profile.ProvisionedDeviceCount);
        Assert.False(profile.GetTaskAllow);
        Assert.Equal("production", profile.ApsEnvironment);
        Assert.Equal("Z9Y8X7W6V5", profile.TeamIdentifier);
    }

    [Fact]
    public void TryParsePlist_WithoutOptionalKeys_ReturnsDefaults()
    {
        var profile = ProvisioningProfileReader.TryParsePlist(MinimalPlist);

        Assert.NotNull(profile);
        Assert.Equal("Profilo minimo", profile.Name);
        Assert.Null(profile.TeamName);
        Assert.Null(profile.TeamIdentifier);
        Assert.Null(profile.ExpirationDate);
        Assert.False(profile.ProvisionsAllDevices);
        Assert.Equal(0, profile.ProvisionedDeviceCount);
        Assert.False(profile.GetTaskAllow);
        Assert.Null(profile.ApsEnvironment);
    }

    [Fact]
    public void TryParsePlist_EmptyArrays_ReturnsNoTeamAndNoDevices()
    {
        var profile = ProvisioningProfileReader.TryParsePlist(EmptyArraysPlist);

        Assert.NotNull(profile);
        Assert.Equal("Profilo con array vuoti", profile.Name);
        Assert.Null(profile.TeamIdentifier);
        Assert.Equal(0, profile.ProvisionedDeviceCount);
        Assert.False(profile.GetTaskAllow);
        Assert.Null(profile.ApsEnvironment);
    }

    [Fact]
    public void TryParsePlist_EmptyDictionary_ReturnsProfileWithDefaults()
    {
        var profile = ProvisioningProfileReader.TryParsePlist("""<plist version="1.0"><dict/></plist>""");

        Assert.NotNull(profile);
        Assert.Equal(new ProvisioningProfile(null, null, null, null, false, 0, false, null), profile);
    }

    [Theory]
    [InlineData("2027-01-15T09:30:00Z")]
    [InlineData("2027-01-15T09:30:00.000Z")]
    [InlineData("2027-01-15T10:30:00+01:00")]
    [InlineData("2027-01-15T04:30:00-05:00")]
    [InlineData("2027-01-15T09:30:00")]
    [InlineData("2027-01-15T09:30Z")]
    [InlineData("  2027-01-15T09:30:00Z  ")]
    public void TryParsePlist_IsoDate_IsReadAsTheSameInstant(string dateText)
    {
        var profile = ProvisioningProfileReader.TryParsePlist(PlistWithExpiration(dateText));

        Assert.NotNull(profile);
        Assert.Equal<DateTimeOffset?>(new DateTimeOffset(2027, 1, 15, 9, 30, 0, TimeSpan.Zero), profile.ExpirationDate);
    }

    [Fact]
    public void TryParsePlist_IsoDateWithFractionalSeconds_KeepsTheFraction()
    {
        var profile = ProvisioningProfileReader.TryParsePlist(PlistWithExpiration("2027-01-15T09:30:00.1234567Z"));

        Assert.NotNull(profile);
        Assert.Equal<DateTimeOffset?>(new DateTimeOffset(2027, 1, 15, 9, 30, 0, TimeSpan.Zero).AddTicks(1234567), profile.ExpirationDate);
    }

    [Fact]
    public void TryParsePlist_DateWithZ_KeepsZeroOffset()
    {
        var profile = ProvisioningProfileReader.TryParsePlist(PlistWithExpiration("2027-06-30T23:59:59Z"));

        Assert.NotNull(profile);
        Assert.Equal<DateTimeOffset?>(new DateTimeOffset(2027, 6, 30, 23, 59, 59, TimeSpan.Zero), profile.ExpirationDate);
        Assert.Equal<TimeSpan?>(TimeSpan.Zero, profile.ExpirationDate?.Offset);
    }

    [Fact]
    public void TryParsePlist_DateOnly_IsReadAsMidnightUtc()
    {
        var profile = ProvisioningProfileReader.TryParsePlist(PlistWithExpiration("2027-01-15"));

        Assert.NotNull(profile);
        Assert.Equal<DateTimeOffset?>(new DateTimeOffset(2027, 1, 15, 0, 0, 0, TimeSpan.Zero), profile.ExpirationDate);
    }

    [Theory]
    [InlineData("")]
    [InlineData("non disponibile")]
    [InlineData("15/01/2027 09:30")]
    [InlineData("2027-13-45T99:99:99Z")]
    [InlineData("01/15/2027")]
    public void TryParsePlist_InvalidDate_ReturnsProfileWithoutExpiration(string dateText)
    {
        var profile = ProvisioningProfileReader.TryParsePlist(PlistWithExpiration(dateText));

        Assert.NotNull(profile);
        Assert.Equal("Profilo con scadenza", profile.Name);
        Assert.Null(profile.ExpirationDate);
    }

    [Fact]
    public void TryParsePlist_ValuesOfUnexpectedType_AreIgnored()
    {
        const string plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0">
            <dict>
                <key>Name</key>
                <integer>42</integer>
                <key>TeamName</key>
                <array><string>Elettrondata S.r.l.</string></array>
                <key>TeamIdentifier</key>
                <string>A1B2C3D4E5</string>
                <key>ExpirationDate</key>
                <integer>20270115</integer>
                <key>ProvisionsAllDevices</key>
                <string>true</string>
                <key>ProvisionedDevices</key>
                <string>00008110-000A1B2C3D4E5F60</string>
                <key>Entitlements</key>
                <array/>
            </dict>
            </plist>
            """;

        var profile = ProvisioningProfileReader.TryParsePlist(plist);

        Assert.NotNull(profile);
        Assert.Null(profile.Name);
        Assert.Null(profile.TeamName);
        Assert.Equal("A1B2C3D4E5", profile.TeamIdentifier);
        Assert.Null(profile.ExpirationDate);
        Assert.False(profile.ProvisionsAllDevices);
        Assert.Equal(0, profile.ProvisionedDeviceCount);
        Assert.False(profile.GetTaskAllow);
        Assert.Null(profile.ApsEnvironment);
    }

    [Fact]
    public void TryParsePlist_BlankStringsAndKeysWithoutValue_AreTreatedAsMissing()
    {
        const string plist = """
            <plist version="1.0">
            <dict>
                <key>Name</key>
                <string>   </string>
                <key>TeamIdentifier</key>
                <array>
                    <string></string>
                    <string> A1B2C3D4E5 </string>
                </array>
                <key>TeamName</key>
            </dict>
            </plist>
            """;

        var profile = ProvisioningProfileReader.TryParsePlist(plist);

        Assert.NotNull(profile);
        Assert.Null(profile.Name);
        Assert.Equal("A1B2C3D4E5", profile.TeamIdentifier);
        Assert.Null(profile.TeamName);
    }

    [Fact]
    public void TryParsePlist_LeadingWhitespaceAndByteOrderMark_AreTolerated()
    {
        var profile = ProvisioningProfileReader.TryParsePlist("﻿ \r\n" + MinimalPlist + "\r\n");

        Assert.NotNull(profile);
        Assert.Equal("Profilo minimo", profile.Name);
    }

    [Fact]
    public void TryParsePlist_RootDictionaryWithoutPlistElement_IsAccepted()
    {
        var profile = ProvisioningProfileReader.TryParsePlist("<dict><key>Name</key><string>Profilo senza radice plist</string></dict>");

        Assert.NotNull(profile);
        Assert.Equal("Profilo senza radice plist", profile.Name);
    }

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    [InlineData("non è un documento XML")]
    [InlineData("<plist version=\"1.0\"><dict>")]
    [InlineData("<plist version=\"1.0\"><dict><key>Name</key><string>Profilo</dict></plist>")]
    [InlineData("<?xml version=\"1.0\"?><root><dict/></root>")]
    [InlineData("<plist version=\"1.0\"><array><string>Profilo</string></array></plist>")]
    [InlineData("<plist version=\"1.0\"></plist>")]
    [InlineData("<plist version=\"1.0\"><dict/></plist><plist/>")]
    [InlineData("<plist version=\"1.0\"><dict><key>Name</key><string>A & B</string></dict></plist>")]
    public void TryParsePlist_MalformedOrUnexpectedXml_ReturnsNull(string xml)
    {
        Assert.Null(ProvisioningProfileReader.TryParsePlist(xml));
    }

    [Fact]
    public void TryParsePlist_NullInput_ReturnsNull()
    {
        Assert.Null(ProvisioningProfileReader.TryParsePlist(null!));
    }

    [Fact]
    public void TryParsePlist_DoctypeWithEntityDeclarations_DoesNotExpandEntities()
    {
        const string plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist [
                <!ENTITY interno "VALORE ESPANSO">
                <!ENTITY esterno SYSTEM "file:///etc/hosts">
            ]>
            <plist version="1.0">
            <dict>
                <key>Name</key>
                <string>&interno;</string>
                <key>TeamName</key>
                <string>&esterno;</string>
            </dict>
            </plist>
            """;

        Assert.Null(ProvisioningProfileReader.TryParsePlist(plist));
    }

    [Fact]
    public void TryParsePlist_DoctypeWithUnusedEntityDeclarations_IsParsed()
    {
        const string plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist [
                <!ENTITY esterno SYSTEM "file:///etc/hosts">
            ]>
            <plist version="1.0">
            <dict>
                <key>Name</key>
                <string>Profilo con DTD interna</string>
            </dict>
            </plist>
            """;

        var profile = ProvisioningProfileReader.TryParsePlist(plist);

        Assert.NotNull(profile);
        Assert.Equal("Profilo con DTD interna", profile.Name);
    }

    [Fact]
    public void TryRead_BinaryEnvelopeBeforeAndAfterPlist_ReadsProfile()
    {
        var bytes = Wrap(CompletePlist);

        var profile = ProvisioningProfileReader.TryRead(bytes);

        Assert.NotNull(profile);
        Assert.Equal("Mobile Tools Sviluppo", profile.Name);
        Assert.Equal("A1B2C3D4E5", profile.TeamIdentifier);
        Assert.Equal(3, profile.ProvisionedDeviceCount);
        Assert.True(profile.GetTaskAllow);
    }

    [Fact]
    public void TryRead_ResultMatchesParsingThePlistDirectly()
    {
        var fromEnvelope = ProvisioningProfileReader.TryRead(Wrap(EnterprisePlist));
        var fromText = ProvisioningProfileReader.TryParsePlist(EnterprisePlist);

        Assert.NotNull(fromEnvelope);
        Assert.Equal(fromText, fromEnvelope);
    }

    [Fact]
    public void TryRead_Utf8Characters_AreDecoded()
    {
        const string plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0">
            <dict>
                <key>Name</key>
                <string>Profilo àèéìòù – Città</string>
                <key>TeamName</key>
                <string>Società di prova</string>
            </dict>
            </plist>
            """;

        var profile = ProvisioningProfileReader.TryRead(Wrap(plist));

        Assert.NotNull(profile);
        Assert.Equal("Profilo àèéìòù – Città", profile.Name);
        Assert.Equal("Società di prova", profile.TeamName);
    }

    [Fact]
    public void TryRead_PlistWithoutXmlDeclaration_IsFoundByPlistElement()
    {
        const string plist = """<plist version="1.0"><dict><key>Name</key><string>Profilo senza dichiarazione</string></dict></plist>""";

        var profile = ProvisioningProfileReader.TryRead(Wrap(plist));

        Assert.NotNull(profile);
        Assert.Equal("Profilo senza dichiarazione", profile.Name);
    }

    [Fact]
    public void TryRead_PlistAtTheVeryStartAndEnd_IsRead()
    {
        var profile = ProvisioningProfileReader.TryRead(Encoding.UTF8.GetBytes(MinimalPlist));

        Assert.NotNull(profile);
        Assert.Equal("Profilo minimo", profile.Name);
    }

    [Fact]
    public void TryRead_EmptyInput_ReturnsNull()
    {
        Assert.Null(ProvisioningProfileReader.TryRead(ReadOnlySpan<byte>.Empty));
        Assert.Null(ProvisioningProfileReader.TryRead([]));
    }

    [Fact]
    public void TryRead_BytesWithoutPlist_ReturnsNull()
    {
        byte[] bytes = [.. CmsPrefix, .. Encoding.ASCII.GetBytes("contenuto privo di elenco di proprieta"), .. CmsSuffix];

        Assert.Null(ProvisioningProfileReader.TryRead(bytes));
    }

    [Fact]
    public void TryRead_RandomBytes_ReturnsNull()
    {
        var bytes = new byte[4096];
        for (var index = 0; index < bytes.Length; index++)
        {
            bytes[index] = (byte)((index * 7919 + 13) % 251);
        }

        Assert.Null(ProvisioningProfileReader.TryRead(bytes));
    }

    [Fact]
    public void TryRead_XmlDeclarationWithoutPlistClosing_ReturnsNull()
    {
        byte[] bytes = [.. CmsPrefix, .. Encoding.UTF8.GetBytes("<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>Name</key>"), .. new byte[] { 0x00, 0xFF, 0x00 }];

        Assert.Null(ProvisioningProfileReader.TryRead(bytes));
    }

    [Fact]
    public void TryRead_TruncatedPlist_ReturnsNull()
    {
        var plistBytes = Encoding.UTF8.GetBytes(CompletePlist);
        var truncated = plistBytes.AsSpan(0, plistBytes.Length / 2).ToArray();

        Assert.Null(ProvisioningProfileReader.TryRead([.. CmsPrefix, .. truncated]));
    }

    [Fact]
    public void TryRead_MalformedXmlInsideEnvelope_ReturnsNull()
    {
        const string malformed = """<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>Name</key><string>Profilo</dict></plist>""";

        Assert.Null(ProvisioningProfileReader.TryRead(Wrap(malformed)));
    }

    [Fact]
    public void TryRead_ClosingTagBeforeDeclaration_IsIgnored()
    {
        byte[] bytes = [.. Encoding.ASCII.GetBytes("</plist>"), .. CmsPrefix, .. Encoding.UTF8.GetBytes(MinimalPlist), .. CmsSuffix];

        var profile = ProvisioningProfileReader.TryRead(bytes);

        Assert.NotNull(profile);
        Assert.Equal("Profilo minimo", profile.Name);
    }

    private static byte[] Wrap(string plist) => [.. CmsPrefix, .. Encoding.UTF8.GetBytes(plist), .. CmsSuffix];

    private static string PlistWithExpiration(string dateText) => $"""
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0">
        <dict>
            <key>Name</key>
            <string>Profilo con scadenza</string>
            <key>ExpirationDate</key>
            <date>{dateText}</date>
        </dict>
        </plist>
        """;
}
