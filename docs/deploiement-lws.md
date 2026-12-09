# Déployer AgriPilot sur un VPS LWS

Ce guide met AgriPilot en ligne sur un VPS LWS, en HTTPS, avec Docker. Comptez environ une heure la première fois.

> **Non vérifié sur un vrai serveur.** Les fichiers de ce guide ont été validés avec `docker compose config`, mais les
> images n'ont jamais été construites ni lancées sur un VPS (pas de démon Docker dans l'environnement de développement).
> Faites le premier déploiement comme un essai, et vérifiez chaque étape.

## Ce qu'il vous faut

| Élément | Détail |
|---|---|
| Un VPS LWS | Linux (Debian 12 ou Ubuntu 24.04), accès root en SSH, 2 Go de mémoire au minimum (4 Go conseillés : la construction des images en consomme). |
| Un nom de domaine | Par exemple `ferme.exemple.com`, avec accès à sa zone DNS. |
| Les ports 80 et 443 ouverts | Dans le pare-feu du VPS (panneau LWS). Le port 22 pour SSH. |

Un hébergement web mutualisé (formules « Perso », « Starter »…) ne convient pas : il n'a pas Docker. Les formules
cPanel de LWS proposent un gestionnaire Node.js, mais ce guide ne les couvre pas ; demandez au support LWS si
PostgreSQL y est utilisable par une application Node.js avant de choisir cette voie.

**Vos accès (mot de passe root, clé SSH, secrets) ne vont jamais dans le dépôt Git ni dans un message.** Ils restent
sur le serveur, dans le fichier `.env`, et dans votre gestionnaire de mots de passe.

## 1. Faire pointer le domaine vers le VPS

Dans la zone DNS du domaine (panneau LWS > Domaines > Zone DNS), créez un enregistrement :

- Type `A`, nom `ferme` (ou `@` pour le domaine nu), valeur : l'adresse IP du VPS.

Attendez que la résolution fonctionne avant de continuer (quelques minutes à quelques heures) :

```bash
ping ferme.exemple.com
```

Le certificat HTTPS ne peut pas être obtenu tant que le nom ne pointe pas vers le serveur.

## 2. Préparer le serveur

Connectez-vous en SSH :

```bash
ssh root@ADRESSE_IP_DU_VPS
```

Installez Docker (script officiel) et Git :

```bash
apt-get update && apt-get install -y git curl
```

```bash
curl -fsSL https://get.docker.com | sh
```

Vérifiez :

```bash
docker compose version
```

## 3. Récupérer l'application

```bash
git clone https://github.com/siaoctawacta/Gestiondeferme.git /opt/agripilot
```

```bash
cd /opt/agripilot
```

Si le dépôt est privé, GitHub demandera un identifiant : utilisez un jeton d'accès personnel en lecture seule
(GitHub > Settings > Developer settings > Personal access tokens), pas votre mot de passe.

## 4. Écrire le fichier `.env`

```bash
cp .env.example .env && chmod 600 .env
```

Générez les secrets **sur le serveur** :

```bash
openssl rand -hex 24      # POSTGRES_PASSWORD
openssl rand -base64 48   # JWT_SECRET
openssl rand -base64 32   # TOTP_ENC_KEY
```

Puis éditez `.env` (`nano .env`) :

| Variable | Valeur |
|---|---|
| `POSTGRES_PASSWORD` | Le premier secret (pas de caractères `@ : / ?`). |
| `JWT_SECRET` | Le deuxième secret. |
| `TOTP_ENC_KEY` | Le troisième secret. **À conserver avec vos sauvegardes.** |
| `DOMAIN` | `ferme.exemple.com` (sans `https://`). |
| `WEB_ORIGIN` | `https://ferme.exemple.com` (exactement l'adresse tapée dans le navigateur). |
| `APP_URL` | `https://ferme.exemple.com` (adresse encodée dans les QR codes). |
| `SEED_ADMIN_EMAIL` | L'e-mail du premier administrateur. |
| `SEED_ADMIN_PASSWORD` | Son mot de passe, 10 caractères au minimum, long et unique. |
| `DEMO_PASSWORD`, `ALLOW_DEMO_SEED` | **Laissez vides.** Ne chargez pas la démonstration en production. |

Gardez une copie de ce `.env` dans votre gestionnaire de mots de passe : sans `TOTP_ENC_KEY`, les doubles
authentifications enregistrées ne fonctionnent plus après une restauration.

## 5. Lancer

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --build
```

La première construction prend plusieurs minutes. Les migrations de la base s'appliquent seules au démarrage de l'API.

Créez le premier administrateur (une seule fois) :

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml run --rm api npx prisma db seed
```

Vérifiez que tout tourne :

```bash
docker compose ps
```

```bash
curl -I https://ferme.exemple.com/api/health
```

Ouvrez `https://ferme.exemple.com`, connectez-vous avec l'administrateur : l'écran « Activer la double
authentification » s'affiche (application Google Authenticator, Authy ou 2FAS). **Notez les codes de secours.**

Ensuite : videz `SEED_ADMIN_PASSWORD` dans `.env` (il ne sert plus), puis créez les vrais comptes dans
Administration > Utilisateurs.

## 6. Sauvegardes

Le script `scripts/backup.sh` enregistre la base et les fichiers téléversés dans `/opt/agripilot/backups` et garde
14 jours. Essayez-le une fois :

```bash
./scripts/backup.sh
```

Puis programmez-le chaque nuit (`crontab -e`) :

```
0 2 * * * cd /opt/agripilot && ./scripts/backup.sh >> backups/backup.log 2>&1
```

Une sauvegarde qui reste sur le même serveur ne protège pas d'une panne du serveur : copiez régulièrement le dossier
`backups` ailleurs (votre ordinateur, un autre stockage). La restauration est décrite dans le
[README](../README.md#sauvegarde-et-restauration) ; testez-en une avant de compter dessus.

## 7. Mettre à jour

```bash
cd /opt/agripilot && ./scripts/backup.sh && git pull
```

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --build
```

## En cas de problème

| Symptôme | Piste |
|---|---|
| Le navigateur affiche une erreur de certificat | Le domaine ne pointe pas encore vers le VPS, ou le port 80/443 est fermé. `docker compose -f docker-compose.yml -f docker-compose.prod.yml logs caddy`. |
| « Erreur 502 » à la connexion | L'API n'a pas démarré : `docker compose logs api` (variable manquante dans `.env`, base injoignable). |
| La connexion réussit puis la session se perd | `WEB_ORIGIN` ne correspond pas exactement à l'adresse du navigateur, ou le site est ouvert en `http://`. |
| La construction s'arrête, serveur figé | Mémoire insuffisante : prenez un VPS plus grand ou ajoutez un fichier d'échange (swap). |
| Trop de tentatives de connexion bloquées pour tout le monde | `TRUST_PROXY` : le fichier de production le met à `2` ; ne le changez pas. |

## Ce que ce guide ne couvre pas

- La surveillance du serveur, les mises à jour de sécurité du système et le durcissement SSH (clé au lieu du mot de passe,
  pare-feu) : à faire comme pour tout serveur exposé.
- L'envoi d'e-mails : l'application n'en envoie pas (alertes dans l'application uniquement).
