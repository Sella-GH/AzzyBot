# syntax=docker/dockerfile:1

# The Ubuntu image of the bot. The build argument CONFIG chooses the configuration, Release or Debug.
# docs/500-operations/045-images.md describes the images.

FROM mcr.microsoft.com/dotnet/sdk:11.0-resolute@sha256:7de6e0973ac8baa9af23acc32c63d6de85604c5ca4371b5af729264520033bd8 AS build
WORKDIR /build

# Only a change of these files repeats the restore
COPY --parents ./*.props ./*.targets ./NuGet.config ./global.json ./src/*/*.csproj ./src/*/Directory.Build.props ./
RUN dotnet restore ./src/AzzyBot.Bot/AzzyBot.Bot.csproj --ucr

COPY ./ ./

# What the image does not know by itself, because it has no Git history: the commit, its date in seconds since 1970 and the lines of code
ARG CONFIG=Release
ARG AZZYBOT_COMMIT=Unknown
ARG AZZYBOT_LOC_CS=0
ARG SOURCE_DATE_EPOCH
RUN dotnet publish ./src/AzzyBot.Bot/AzzyBot.Bot.csproj -c "${CONFIG}" --no-restore --no-self-contained --ucr -o /out \
    -p:AzzyBotCommit="${AZZYBOT_COMMIT}" -p:AzzyBotLocCs="${AZZYBOT_LOC_CS}"

# The package adds the repository of Microsoft, which holds libmsquic. Microsoft replaces the file at this address, and the build then fails until the checksum is raised.
FROM scratch AS packages
ADD --checksum=sha256:b2e7c6b9328e0c6a68bfe5d0045be90ceb192b32e0ca906c6c529b9012726f39 \
    https://packages.microsoft.com/config/ubuntu/26.04/packages-microsoft-prod.deb /packages-microsoft-prod.deb

FROM mcr.microsoft.com/dotnet/runtime:11.0-resolute@sha256:fad8d840dd222027dff2ce6e01386f2d4b436e01d001670c7d0e5b54aa30a5af AS runner

# The cache mounts keep the package lists and the downloads out of the image
RUN --mount=type=bind,from=packages,source=/packages-microsoft-prod.deb,target=/tmp/packages-microsoft-prod.deb \
    --mount=type=cache,target=/var/cache/apt,sharing=locked,id=apt-resolute-runner \
    --mount=type=cache,target=/var/lib/apt,sharing=locked,id=apt-lib-resolute-runner \
  dpkg -i /tmp/packages-microsoft-prod.deb \
  && apt-get update \
  && apt-get upgrade -y \
  && apt-get install -y --no-install-recommends \
    iputils-ping \
    libgssapi-krb5-2 \
    libmsquic \
    libnl-3-200 \
    libnl-route-3-200 \
    libxdp1 \
    libzstd-dev \
  && apt-get autoremove --purge -y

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
