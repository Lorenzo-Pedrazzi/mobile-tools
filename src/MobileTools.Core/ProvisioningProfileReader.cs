using System.Globalization;
using System.Text;
using System.Xml;
using System.Xml.Linq;

namespace MobileTools.Core;

public static class ProvisioningProfileReader
{
    private static readonly string[] IsoDateFormats =
    [
        "yyyy-MM-dd'T'HH:mm:ssK",
        "yyyy-MM-dd'T'HH:mm:ss.FFFFFFFK",
        "yyyy-MM-dd'T'HH:mmK",
        "yyyy-MM-dd",
    ];

    private static ReadOnlySpan<byte> XmlDeclaration => "<?xml"u8;

    private static ReadOnlySpan<byte> PlistOpening => "<plist"u8;

    private static ReadOnlySpan<byte> PlistClosing => "</plist>"u8;

    public static ProvisioningProfile? TryRead(ReadOnlySpan<byte> embeddedMobileProvision)
    {
        var start = embeddedMobileProvision.IndexOf(XmlDeclaration);
        if (start < 0)
        {
            start = embeddedMobileProvision.IndexOf(PlistOpening);
        }

        if (start < 0)
        {
            return null;
        }

        var remainder = embeddedMobileProvision[start..];
        var end = remainder.IndexOf(PlistClosing);
        if (end < 0)
        {
            return null;
        }

        var plistBytes = remainder[..(end + PlistClosing.Length)];
        return TryParsePlist(Encoding.UTF8.GetString(plistBytes));
    }

    public static ProvisioningProfile? TryParsePlist(string plistXml)
    {
        if (string.IsNullOrWhiteSpace(plistXml))
        {
            return null;
        }

        var root = TryLoadRoot(plistXml.Trim().TrimStart('﻿').TrimStart());
        if (root is null)
        {
            return null;
        }

        var dictionary = root.Name.LocalName switch
        {
            "plist" => root.Elements().FirstOrDefault(),
            "dict" => root,
            _ => null,
        };

        if (dictionary is null || dictionary.Name.LocalName != "dict")
        {
            return null;
        }

        var entries = ReadDictionary(dictionary);
        var entitlements = entries.TryGetValue("Entitlements", out var entitlementsElement) && entitlementsElement.Name.LocalName == "dict"
            ? ReadDictionary(entitlementsElement)
            : new Dictionary<string, XElement>(StringComparer.Ordinal);

        return new ProvisioningProfile(
            Name: ReadString(entries, "Name"),
            TeamName: ReadString(entries, "TeamName"),
            TeamIdentifier: ReadFirstString(entries, "TeamIdentifier"),
            ExpirationDate: ReadDate(entries, "ExpirationDate"),
            ProvisionsAllDevices: ReadBoolean(entries, "ProvisionsAllDevices"),
            ProvisionedDeviceCount: ReadArrayCount(entries, "ProvisionedDevices"),
            GetTaskAllow: ReadBoolean(entitlements, "get-task-allow"),
            ApsEnvironment: ReadString(entitlements, "aps-environment"));
    }

    private static XElement? TryLoadRoot(string xml)
    {
        var settings = new XmlReaderSettings
        {
            DtdProcessing = DtdProcessing.Ignore,
            XmlResolver = null,
            IgnoreComments = true,
            IgnoreProcessingInstructions = true,
            IgnoreWhitespace = true,
        };

        try
        {
            using var textReader = new StringReader(xml);
            using var xmlReader = XmlReader.Create(textReader, settings);
            return XDocument.Load(xmlReader, LoadOptions.None).Root;
        }
        catch (XmlException)
        {
            return null;
        }
        catch (InvalidOperationException)
        {
            return null;
        }
    }

    private static Dictionary<string, XElement> ReadDictionary(XElement dictionary)
    {
        var entries = new Dictionary<string, XElement>(StringComparer.Ordinal);
        string? pendingKey = null;

        foreach (var element in dictionary.Elements())
        {
            if (element.Name.LocalName == "key")
            {
                pendingKey = element.Value.Trim();
                continue;
            }

            if (pendingKey is not null)
            {
                entries.TryAdd(pendingKey, element);
                pendingKey = null;
            }
        }

        return entries;
    }

    private static string? ReadString(Dictionary<string, XElement> entries, string key)
        => entries.TryGetValue(key, out var element) && element.Name.LocalName == "string"
            ? Clean(element.Value)
            : null;

    private static string? ReadFirstString(Dictionary<string, XElement> entries, string key)
    {
        if (!entries.TryGetValue(key, out var element))
        {
            return null;
        }

        return element.Name.LocalName switch
        {
            "array" => element.Elements()
                .Where(item => item.Name.LocalName == "string")
                .Select(item => Clean(item.Value))
                .FirstOrDefault(value => value is not null),
            "string" => Clean(element.Value),
            _ => null,
        };
    }

    private static DateTimeOffset? ReadDate(Dictionary<string, XElement> entries, string key)
    {
        if (!entries.TryGetValue(key, out var element) || element.Name.LocalName is not ("date" or "string"))
        {
            return null;
        }

        var text = element.Value.Trim();
        return DateTimeOffset.TryParseExact(text, IsoDateFormats, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var value)
            ? value
            : null;
    }

    private static bool ReadBoolean(Dictionary<string, XElement> entries, string key)
        => entries.TryGetValue(key, out var element) && element.Name.LocalName == "true";

    private static int ReadArrayCount(Dictionary<string, XElement> entries, string key)
        => entries.TryGetValue(key, out var element) && element.Name.LocalName == "array"
            ? element.Elements().Count()
            : 0;

    private static string? Clean(string value)
        => string.IsNullOrWhiteSpace(value) ? null : value.Trim();
}
