# syntax=docker/dockerfile:1

# The Alpine image of the bot. The build argument CONFIG chooses the configuration, Release or Debug.
# docs/500-operations/045-images.md describes the images.

FROM mcr.microsoft.com/dotnet/sdk:11.0-alpine3.24@sha256:92a0af16d2c12d44bcbac29e985153764654e7242a42f3627cb5e03aa0a71a73 AS build
WORKDIR /build

# Only a change of these files repeats the restore
COPY --parents ./*.props ./*.targets ./Nuget.config ./global.json ./src/*/*.csproj ./src/*/Directory.Build.props ./
RUN dotnet restore ./src/AzzyBot.Bot/AzzyBot.Bot.csproj --configfile ./Nuget.config --ucr

COPY ./ ./

# What the image does not know by itself, because it has no Git history: the commit, its date in seconds since 1970 and the lines of code
ARG CONFIG=Release
ARG AZZYBOT_COMMIT=Unknown
ARG AZZYBOT_LOC_CS=0
ARG SOURCE_DATE_EPOCH
RUN dotnet publish ./src/AzzyBot.Bot/AzzyBot.Bot.csproj -c "${CONFIG}" --no-restore --no-self-contained --ucr -o /out \
    -p:AzzyBotCommit="${AZZYBOT_COMMIT}" -p:AzzyBotLocCs="${AZZYBOT_LOC_CS}"

# The variant extra brings the cultures and the time zones
FROM mcr.microsoft.com/dotnet/runtime:11.0-alpine3.24-extra@sha256:f13eaef50307a49c7ec233bd28e7d86747e65be0f171f92e707f7e67f856e857 AS runner

# The cache mount keeps the package lists and the downloads out of the image
RUN --mount=type=cache,target=/var/cache/apk,sharing=locked,id=apk-runner \
  apk upgrade --update-cache \
  && apk add \
    iputils-ping \
    krb5-libs \
    libmsquic \
    zstd-dev

ENV DOTNET_EnableCrashReport=1 \
    DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=false \
    LANG=en_GB.UTF-8 \
    LC_ALL=en_GB.UTF-8

WORKDIR /app

# The files of the bot belong to root, and these are the two folders that it writes into
RUN mkdir -p ./Logs ./Modules/AzuraCast/Files \
  && chown "${APP_UID}:${APP_UID}" ./Logs ./Modules/AzuraCast/Files

COPY --link --from=build /out /app/

USER $APP_UID

ENTRYPOINT ["./AzzyBot"]
