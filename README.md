# waydroid-selkies

Waydroid (Android complet dans LXC) accessible depuis un navigateur, construit sur
[`linuxserver/baseimage-selkies`](https://github.com/linuxserver/docker-baseimage-selkies)
en mode Wayland (pixelflux + labwc). L'image est construite par GitHub Actions et publiée sur
GHCR : `ghcr.io/yogui26/waydroid-selkies`.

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

### Docker dans un LXC Proxmox

Testé sur Proxmox (noyau `7.0.x-pve`), Docker dans un LXC **privilégié** :

1. **Sur le nœud Proxmox** : le noyau PVE a binder compilé avec binderfs, donc
   `modprobe binder_linux` ne crée pas `/dev/binder` (c'est normal, Waydroid monte binderfs lui-même).
   ```bash
   modprobe binder_linux
   echo binder_linux > /etc/modules-load.d/binder.conf
   grep binder /proc/filesystems   # nodev  binder
   ```
2. **`/etc/pve/lxc/<ID>.conf`** :
   ```
   features: nesting=1
   lxc.cgroup2.devices.allow: a
   lxc.cap.drop:
   ```
   Ne **pas** ajouter de `lxc.mount.entry` pour `/dev/*binder` : ces nœuds n'existent pas avec binderfs
   et le LXC refuserait de démarrer.
3. Vérifier dans le LXC que binderfs peut être monté :
   `mkdir -p /tmp/bt && mount -t binder binder /tmp/bt && ls /tmp/bt && umount /tmp/bt`.
   En cas de `Permission denied`, ajouter `lxc.apparmor.profile: unconfined` au LXC (moins isolé).

Les nœuds `/dev/loop*` (absents d'un LXC) sont créés automatiquement au démarrage du conteneur.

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
| `WAYDROID_SYSTEM_TYPE` | `VANILLA` | `VANILLA` ou `GAPPS` (Play Store). Modifiable après coup : au redémarrage, l'image système est retéléchargée (`waydroid init -f`), les données Android sont conservées. |
| `WAYDROID_ARM_TRANSLATION` | `none` | `libhoudini` (conseillé sur CPU Intel) ou `libndk` (conseillé sur AMD) pour lancer les apps ARM uniquement. Modifiable à tout moment : installé/retiré au redémarrage via [waydroid_script](https://github.com/casualsnek/waydroid_script). |
| `WAYDROID_FORCE_SOFTWARE_RENDERING` | `false` | `true` = rendu swiftshader (pas de GPU, ou GPU NVIDIA). |
| `CUSTOM_USER` / `PASSWORD` | – | Authentification de l'interface web Selkies. |
| `PUID` / `PGID` / `TZ` | – | Conventions linuxserver. |

Sans `/dev/dri`, Waydroid bascule automatiquement en rendu logiciel.

### Réinitialiser complètement Android

```bash
docker compose down
docker volume rm <projet>_waydroid-data      # images + système
rm -rf ./config/.local/share/waydroid           # données utilisateur Android
docker compose up -d
```

### Apps ARM uniquement

Waydroid x86_64 ne lance que les apps x86/x86_64 ou « universelles ». Pour les apps ARM uniquement,
mettre `WAYDROID_ARM_TRANSLATION=libhoudini` (ou `libndk`) et redémarrer le conteneur.
Seul le code CPU ARM est traduit (plus lent) ; le rendu graphique reste accéléré par le GPU.
Vérifier dans Android : `getprop ro.product.cpu.abilist` doit contenir `arm64-v8a`.

### Play Store (GAPPS) : certifier l'appareil

Google bloque les appareils non certifiés. Récupérer l'ID dans un shell Android :

```bash
docker exec -it waydroid waydroid shell
# puis, dans le shell Android :
ANDROID_RUNTIME_ROOT=/apex/com.android.runtime ANDROID_DATA=/data ANDROID_TZDATA_ROOT=/apex/com.android.tzdata ANDROID_I18N_ROOT=/apex/com.android.i18n sqlite3 /data/data/com.google.android.gsf/databases/gservices.db "select * from main where name = \"android_id\";"
```

puis l'enregistrer sur https://www.google.com/android/uncertified et redémarrer le conteneur (la prise en compte peut prendre un moment).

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
   (Profil → Packages → waydroid-selkies → Package settings → Change visibility),
   soit faire `docker login ghcr.io` sur le serveur avec un token `read:packages`.

## Limites connues

- Hôte avec Secure Boot / noyau sans binder : impossible sans changer de noyau.
- Le premier démarrage peut afficher un écran vide le temps qu'Android boote.
- GPU NVIDIA : pas d'accélération dans Android, utiliser `WAYDROID_FORCE_SOFTWARE_RENDERING=true`.
- Le réseau Android passe par un NAT (`waydroid0`) à l'intérieur du conteneur.
