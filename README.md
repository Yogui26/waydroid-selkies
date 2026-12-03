# wayland-selkies

Waydroid (Android complet dans LXC) accessible depuis un navigateur, construit sur
[`linuxserver/baseimage-selkies`](https://github.com/linuxserver/docker-baseimage-selkies)
en mode Wayland (pixelflux + labwc). L'image est construite par GitHub Actions et publiée sur
GHCR : `ghcr.io/yogui26/wayland-selkies`.

## Fonctionnement

```
navigateur ──https:3001──> Selkies / pixelflux (wayland-1)
                              └─ labwc (wayland-0)
                                   └─ waydroid show-full-ui  (user abc, session D-Bus)
s6: svc-waydroid ── waydroid container start (root) ── LXC ── Android
```

| Fichier | Rôle |
|---|---|
| `Dockerfile` | Base Selkies `debiantrixie` + Waydroid depuis repo.waydro.id, mode Wayland activé |
| `root/etc/s6-overlay/s6-rc.d/init-waydroid-config` | Vérifie binder, prépare la délégation cgroup v2 pour LXC |
| `root/etc/s6-overlay/s6-rc.d/svc-waydroid` | `waydroid init` au 1er démarrage, puis `waydroid container start` |
| `root/usr/local/bin/waydroid-launch` | Lancé par l'autostart labwc : attend le service puis ouvre l'UI Android |
| `.github/workflows/build.yml` | Build + push sur GHCR (push sur `main`, tags `v*`, rebuild hebdo) |

## Prérequis sur l'hôte Docker (indispensable)

Waydroid a besoin du driver **binder** dans le **noyau de l'hôte** ; un conteneur ne peut pas le fournir.

```bash
# vérifier
grep binder /proc/filesystems

# sinon, charger le module (Ubuntu : sudo apt install linux-modules-extra-$(uname -r))
sudo modprobe binder_linux

# le rendre permanent
echo binder_linux | sudo tee /etc/modules-load.d/binder.conf
```

Les noyaux zen / xanmod / la plupart des noyaux Arch l'ont déjà. Debian stock : selon la version,
il peut falloir un noyau qui active `CONFIG_ANDROID_BINDER_IPC` / `CONFIG_ANDROID_BINDERFS`.

Le conteneur doit être `privileged` (montage binderfs, LXC, bridge réseau `waydroid0`).

## Utilisation

```bash
docker compose pull
docker compose up -d
docker compose logs -f waydroid
```

Puis ouvrir `https://<ip-du-serveur>:3001` (certificat auto-signé).
**Premier démarrage** : `waydroid init` télécharge ~1 Go d'images Android, puis le premier boot
d'Android prend 1 à 2 minutes.

### Variables

| Variable | Défaut | Description |
|---|---|---|
| `WAYDROID_SYSTEM_TYPE` | `VANILLA` | `VANILLA` ou `GAPPS` (Play Store). Utilisée seulement au 1er init. |
| `WAYDROID_FORCE_SOFTWARE_RENDERING` | `false` | `true` = rendu swiftshader (pas de GPU, ou GPU NVIDIA). |
| `CUSTOM_USER` / `PASSWORD` | – | Authentification de l'interface web Selkies. |
| `PUID` / `PGID` / `TZ` | – | Conventions linuxserver. |

Sans `/dev/dri`, Waydroid bascule automatiquement en rendu logiciel.

### Changer VANILLA ↔ GAPPS / réinitialiser Android

```bash
docker compose down
docker volume rm <projet>_waydroid-data      # images + système
rm -rf ./config/.local/share/waydroid           # données utilisateur Android
docker compose up -d
```

### Commandes utiles

```bash
docker exec -it waydroid waydroid status
docker exec -it waydroid waydroid shell          # shell root Android
docker exec -it waydroid waydroid logcat
docker exec -it waydroid sh -c 'cat /var/lib/waydroid/waydroid.log'
# installer un APK copié dans ./config
docker exec -it -u abc waydroid sh -c 'WAYLAND_DISPLAY=wayland-0 XDG_RUNTIME_DIR=/config/.XDG waydroid app install /config/app.apk'
```

## Publication de l'image

1. Pousse ce dépôt sur GitHub (branche `main`).
2. L'onglet **Actions** construit l'image et la publie sur `ghcr.io/<user>/<repo>:latest`.
3. Le package GHCR est **privé** par défaut : soit le rendre public
   (Profil → Packages → wayland-selkies → Package settings → Change visibility),
   soit faire `docker login ghcr.io` sur le serveur avec un token `read:packages`.

## Limites connues

- Hôte avec Secure Boot / noyau sans binder : impossible sans changer de noyau.
- Le premier démarrage peut afficher un écran vide le temps qu'Android boote.
- GPU NVIDIA : pas d'accélération dans Android, utiliser `WAYDROID_FORCE_SOFTWARE_RENDERING=true`.
- Le réseau Android passe par un NAT (`waydroid0`) à l'intérieur du conteneur.
