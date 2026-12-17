# Déploiement

[← Retour au README](../README.fr.md) · [English](deployment.md)

Comment lancer la stack, y connecter des appareils et la garder en sécurité.

## La stack

Deux services partagent un réseau interne :

- **`paseo`** : le daemon et ses agents, construits à partir de cette image.
- **`paseo-relay`** : le relay où les appareils retrouvent le daemon. C'est le seul service exposé, via Traefik, en TLS.

Le daemon se connecte **vers l'extérieur** au relay, sur le réseau interne. Les clients atteignent le relay par votre nom d'hôte public. Aucun port n'a besoin d'être ouvert sur le daemon lui-même.

## Configuration

Copiez `.env.example` vers `.env` et renseignez-le :

| ⚠ À REMPLACER | Rôle |
|---|---|
| `PASEO_PASSWORD` | Mot de passe que le daemon exige de chaque client |
| `DATA_DIR` | Dossier de l'hôte qui contient les volumes `home`, `stores` et `workspace` |
| `RELAY_HOST` | Nom d'hôte public du relay (il faut un enregistrement DNS vers votre serveur) |
| `CERT_RESOLVER` | Nom de votre certresolver Traefik |
| `GHCR_OWNER` | Compte ou organisation qui publie l'image |

```bash
docker compose up -d --build
```

## Appairer un téléphone ou une tablette

```bash
docker exec -it --user paseo paseo paseo daemon pair
```

La commande affiche un QR code et un lien d'appairage. Scannez le code depuis l'application Paseo, ou collez-y le lien. L'appairage est chiffré de bout en bout : le relay transmet le trafic sans pouvoir le lire.

Traitez le lien d'appairage comme un mot de passe.

## Ajouter d'autres hôtes (NAS, PC, autres serveurs)

Chaque machine fait tourner **son propre daemon** et le pointe vers votre relay public, puis s'appaire séparément. Dans l'environnement de ce daemon :

```yaml
PASEO_RELAY_ENABLED: "true"
PASEO_RELAY_ENDPOINT: "<RELAY_HOST>:443"   # ⚠ À REMPLACER par le nom d'hôte de votre relay
PASEO_RELAY_USE_TLS: "true"
```

Votre application cliente liste ensuite tous les hôtes appairés : un seul téléphone peut tous les piloter.

## Sécurité

- **`PASEO_PASSWORD` est obligatoire.** Le daemon l'impose, et les clients l'envoient dans le canal chiffré : le relay ne le voit jamais.
- **Le relay n'authentifie personne.** Quiconque connaît `RELAY_HOST` peut y brancher son propre daemon. Il ne peut ni lire ni piloter le vôtre, mais il consomme votre bande passante et votre mémoire. Pour un usage personnel, un nom d'hôte peu évident suffit.
- **Pas de basic auth sur le routeur Traefik du relay.** Les clients Paseo ne pourraient plus s'y connecter.
- **TLS uniquement côté public** : le relay est annoncé avec `PASEO_RELAY_PUBLIC_USE_TLS=true`.
- **Les montages définissent ce que les agents peuvent toucher.** Limitez `/workspace` aux projets sur lesquels ils doivent travailler.

## Mettre à jour

1. Choisissez le nouveau tag d'image dans la [CI](build-and-ci.fr.md#tags-et-versions), par exemple `sha-<commit-court>`.
2. Renseignez-le dans le compose et redéployez.
3. Les volumes ne sont pas touchés : configs, caches et workspaces restent en place.

En production, épinglez aussi le relay par digest (⚠ À REMPLACER `<digest>`) :

```yaml
image: ghcr.io/getpaseo/paseo-relay@sha256:<digest>
```
