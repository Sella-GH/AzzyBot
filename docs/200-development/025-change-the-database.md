---
title: Change the database
type: guide
summary: Change an entity of the bot, write its migration with the tool of Entity Framework Core and check that existing data survives.
audience: [agent, human]
covers: [src/AzzyBot.Data/Entities/**, src/AzzyBot.Data/AzzyDbContext.cs, src/AzzyBot.Data/Migrations/**, src/AzzyBot.Data/Services/General/AzzyDbContextFactory.cs, src/AzzyBot.Bot/Extensions/General/IHostExtensions.cs, .config/dotnet-tools.json]
last_reviewed: 2026-12-27
status: current
---

# Change the database

Follow this guide whenever a change adds, removes or changes something that the bot stores.
The bot applies pending migrations itself when it starts, on the database of everyone who runs it, so a migration has to keep the data that is there.

## Before you start

- [Set up your machine](../200-development/005-setup.md).
- Restore the tool of [Entity Framework Core](https://learn.microsoft.com/ef/core/), whose version [.config/dotnet-tools.json](../../.config/dotnet-tools.json) pins:

  ```bash
  dotnet tool restore
  ```

  The tool reads the model through [AzzyDbContextFactory](../../src/AzzyBot.Data/Services/General/AzzyDbContextFactory.cs), so writing and checking a migration needs neither a settings file nor a database.

- Read which [names others depend on](../000-handbook/145-code-rules-of-azzybot.md#names-that-others-depend-on).

## Steps

### Change the entity

The entity classes are in [src/AzzyBot.Data/Entities](../../src/AzzyBot.Data/Entities).
A new entity also needs its `DbSet` in [AzzyDbContext](../../src/AzzyBot.Data/AzzyDbContext.cs).
The rest of the bot reads and writes through [DbActions](../../src/AzzyBot.Data/Services/General/DbActions.cs), so add the access there.

A value that is a secret is stored encrypted, as [the code rules](../000-handbook/145-code-rules-of-azzybot.md#data) say.

### Write the migration

```bash
dotnet ef migrations add <Name> --project src/AzzyBot.Data --startup-project src/AzzyBot.Bot
```

### Read what the tool wrote

Open the new file in [src/AzzyBot.Data/Migrations](../../src/AzzyBot.Data/Migrations) and read `Up` and `Down`.
> [!WARNING]
> A dropped column deletes the data of every user at the next start of the bot.
> The tool can write a renamed property as a dropped column and a new one, so correct that to a rename.

A new column that is not nullable needs a default value that is right for the rows that exist.

### Try it on a database with data

Fill the database of your settings with a run of the old code first, so that the migration meets rows.
Then [run the new code](../200-development/005-setup.md#run-the-bot), which applies the migration when it starts.

## Check the result

```bash
dotnet ef migrations has-pending-model-changes --project src/AzzyBot.Data --startup-project src/AzzyBot.Bot
```

The tool reports that no change of the model is pending.
To start again, take the last migration back:

```bash
dotnet ef migrations remove --offline --project src/AzzyBot.Data --startup-project src/AzzyBot.Bot
```

`--offline` leaves every database as it is.
When a database already has the migration, give the tool its connection string, so that it takes the migration back there too:

```bash
dotnet ef migrations remove --force --connection "<connection string>" --project src/AzzyBot.Data --startup-project src/AzzyBot.Bot
```

## Related

- [The database in the architecture overview](../100-architecture/005-overview.md).
- [Build and test](../200-development/015-build-and-test.md).
