using System;
using System.Diagnostics.CodeAnalysis;
using System.IO;

using Microsoft.Extensions.Configuration;

namespace AzzyBot.Bot.Extensions.General;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "https://github.com/dotnet/sdk/issues/51681")]
public static class IConfigurationManagerExtensions
{
    extension(IConfigurationManager configurationManager)
    {
        public void AddAppConfiguration(string settingsFile)
        {
            configurationManager.AddJsonFile(settingsFile);

            // The build writes this file next to the program, and the settings are read from the folder in which the bot starts.
            configurationManager.AddJsonFile(Path.Join(AppContext.BaseDirectory, "Modules", "Core", "Files", "AppStats.json"));
        }
    }
}
