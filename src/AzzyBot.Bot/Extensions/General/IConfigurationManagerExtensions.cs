using System;
using System.IO;

using Microsoft.Extensions.Configuration;

namespace AzzyBot.Bot.Extensions.General;

internal static class IConfigurationManagerExtensions
{
    extension(IConfigurationManager configurationManager)
    {
        public void AddAppConfiguration(string settingsFile)
        {
            configurationManager.AddJsonFile(settingsFile);

            // The build writes this file next to the program.
            configurationManager.AddJsonFile(Path.Join(AppContext.BaseDirectory, "Modules", "Core", "Files", "AppStats.json"));
        }
    }
}
