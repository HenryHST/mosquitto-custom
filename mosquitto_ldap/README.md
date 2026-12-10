# Home Assistant App: Mosquitto broker (LDAP)

MQTT broker for Home Assistant with optional LDAP authentication via a vendored
[mosquitto-go-auth](../third_party/mosquitto-go-auth/) fork.

![Supports aarch64 Architecture][aarch64-shield] ![Supports amd64 Architecture][amd64-shield]

## About

This app is derived from the [official Home Assistant Mosquitto app](https://github.com/home-assistant/addons/tree/master/mosquitto).
It keeps Home Assistant user authentication (`files` + `http` backends) and
adds optional **LDAP** plus advanced go-auth configuration.

For Kubernetes / minilab deployments, use the standalone image
`ghcr.io/henryhst/mosquitto-custom` instead of this app.

## Forgejo lab SoT

Lab content mirror (no Forgejo image build; HA images stay on GHCR):

- Repo: [git.stadthagen.dev/dev/mosquitto-ldap](https://git.stadthagen.dev/dev/mosquitto-ldap)
- Auto-sync: Forgejo Actions `sync-from-mosquitto-custom` (hourly + dispatch)
- Manual / bootstrap (LAN): `./scripts/forgejo-sync-image-repos.sh mosquitto-ldap`

[mosquitto]: https://mosquitto.org
[aarch64-shield]: https://img.shields.io/badge/aarch64-yes-green.svg
[amd64-shield]: https://img.shields.io/badge/amd64-yes-green.svg
