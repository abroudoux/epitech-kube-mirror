# TCP vs UDP : Protocoles de Transport Réseau

## Voir aussi
- Pour **gRPC et HTTP versions** : Consultez 09-HTTP-GRPC.md
- Pour **CNI et réseau Kubernetes** : Consultez 10-NETWORKING-KUBERNETES.md

---

## Contenu Détaillé

*(Ce fichier contient le détail complet de reponses-2.md Q1)*

### TCP = Transmission Control Protocol

**TCP** = "Je garantis que tout arrive dans l'ordre et sans perte"

#### Phase 1: Établissement de Connexion (Three-way Handshake)

Avant d'envoyer des données, TCP établit une **connexion** :

```
Client                              Serveur
  │                                   │
  ├──── SYN (seq=100) ───────────────→ │
  │                                   │
  │ ←──── SYN-ACK (seq=300, ack=101) ─┤
  │                                   │
  ├──── ACK (seq=101, ack=301) ───────→ │
  │                                   │
  └─────── Connexion établie! ────────→
```

**SYN** = Synchronisation (demande de connexion)
**ACK** = Acknowledge (accusé de réception)

#### Phase 2: Transfert de Données

```
Client                              Serveur
  │                                   │
  ├──── Data (seq=101, "Hello") ─────→ │
  │                                   │
  │ ←──── ACK (ack=106) ──────────────┤
  │   ("J'ai reçu jusqu'à byte 105")  │
  │                                   │
  ├──── Data (seq=106, "World") ─────→ │
  │                                   │
  │ ←──── ACK (ack=111) ──────────────┤
```

Chaque morceau de données reçu doit être **reconnu (ACK)**.

Si le serveur ne répond pas :
- Le client **attend**
- Après un timeout, le client **réessaie**
- Peut réessayer plusieurs fois

#### Phase 3: Fermeture de Connexion (Four-way Handshake)

```
Client                              Serveur
  │                                   │
  ├──── FIN (fin de transmission) ───→ │
  │                                   │
  │ ←──── ACK ─────────────────────────┤
  │                                   │
  │ ←──── FIN ─────────────────────────┤
  │                                   │
  ├──── ACK ──────────────────────────→ │
  │                                   │
  └───── Connexion fermée! ──────────→
```

### UDP = User Datagram Protocol

**UDP** = "Je t'envoie les données, tant pis si tu les reçois"

#### Pas d'Établissement de Connexion

```
Client                              Serveur
  │                                   │
  ├──── Datagram (data) ─────────────→ │
  │                                   │
  ├──── Datagram (data) ─────────────→ │
  │                                   │
  ├──── Datagram (data) ─────────────→ │
```

Pas de handshake. C'est tout.

#### Pas d'Accusé de Réception

Si un datagram se perd :
- Le serveur ne sait pas qu'il a reçu
- Le client ne sait pas que ça s'est perdu
- **Pas de retry automatique**

### Comparaison Complète

| Aspect | TCP | UDP |
|--------|-----|-----|
| **Fiabilité** | Garanti (tout arrive) | Best-effort (peut perdre) |
| **Ordre** | Garanti | Non garanti |
| **Vitesse** | Plus lent (overhead) | Très rapide |
| **Connexion** | Établie avant d'envoyer | Pas de connexion |
| **Contrôle de flux** | Oui (adapte la vitesse) | Non |
| **Accusé de réception** | Oui (ACK) | Non |
| **Utilisation** | Web, email, SSH, FTP | Vidéo, jeux, DNS |

### Détails Techniques: TCP Sequence Numbers

TCP utilise des **numéros de séquence** pour tracker les données :

```
Données envoyées :
  "Hello"   = bytes 0-4   → seq=100, seq=105
  "World"   = bytes 5-9   → seq=105, seq=110

Serveur reçoit :
  "Wor"     → seq=105, seq=108 (perdu les 2 derniers bytes)
  "ld"      → seq=108, seq=110

Serveur dit : "Je n'ai reçu que jusqu'à seq=108"
Client sait : "Les bytes 108-109 sont manquants, je renvoie"
```

### Contrôle de Flux TCP

TCP **ajuste la vitesse d'envoi** selon la capacité du serveur :

```
T0: Client envoie 1 MB/s
    Serveur : "Je peux traiter 100 KB/s max"

T1: Client reçoit la "fenêtre" du serveur : 100 KB/s
    Client ajuste : Envoie maintenant 100 KB/s

Résultat : Pas de surcharge du serveur
```

UDP ne fait pas ça :
- Envoie à la vitesse qu'il veut
- Peut surcharger le serveur
- Le serveur drop les paquets

### Perte de Paquets en Détail

**Scénario**: Client envoie 10 paquets UDP

```
Réseau avec 10% de perte

Envoyé :  P1 P2 P3 P4 P5 P6 P7 P8 P9 P10
Reçu :    P1 -- P3 -- P5 P6 -- P8 P9 P10
          (P2 et P4 perdus : 20% au lieu de 10%)
```

**Avec TCP** : Client renvoie P2 et P4 automatiquement.
**Avec UDP** : Serveur ne sait rien, application n'a pas P2 et P4.

C'est pour ça que **les conteneurs ont remplacé les VMs** pour les applications cloud.

### Résumé des Cas d'Usage

**TCP** :
- HTTP/HTTPS (web)
- SSH (remote login)
- FTP (file transfer)
- Email (SMTP, POP3)
- Kubernetes API Server (communication critique)

**UDP** :
- DNS (requêtes rapides, redondantes)
- Vidéo/audio en streaming (quelques frames perdus = ok)
- Jeux en ligne (latence faible > fiabilité parfaite)
- VoIP (quelques mots perdus = acceptable)

### Pour Kubernetes

L'**API Server** utilise **TCP** parce que:
- ✓ Chaque requête doit arriver intégralement
- ✓ L'ordre doit être maintenu
- ✓ La perte est inacceptable
