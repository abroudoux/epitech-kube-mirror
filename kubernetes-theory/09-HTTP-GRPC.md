# HTTP (Versions) et gRPC + Protocol Buffers

## Fichier Composite

Voir aussi :
- **TCP/UDP** : 08-TCP-UDP-NETWORKING.md
- **Networking K8s** : 10-NETWORKING-KUBERNETES.md

---

## PARTIE 1: HTTP/1 vs HTTP/2 vs HTTP/3

*(Détail de reponses-2.md Q2)*

### HTTP/1.1 (1997-2015)

**HTTP/1.1** = Le protocole web standard pendant 18 ans.

#### Caractéristiques

```
GET /index.html HTTP/1.1
Host: example.com

200 OK
Content-Type: text/html

<html>...</html>
```

**Text-based** : Lisible à l'oeil humain.

#### Problème: Head-of-Line Blocking

Vous demandez 4 fichiers :
1. index.html (1 MB)
2. style.css (100 KB)
3. app.js (500 KB)
4. image.png (2 MB)

```
HTTP/1.1 (connexion unique) :
  ├─ index.html (1 MB) → 1 seconde
  │   "Attends que je finisse avant de télécharger le suivant"
  ├─ style.css (100 KB) → 0.1 seconde
  ├─ app.js (500 KB) → 0.5 seconde
  └─ image.png (2 MB) → 2 secondes
  
Total : ~3.6 secondes
```

**Solution HTTP/1.1** : Ouvrir **6 connexions TCP en parallèle**

Mais **6 connexions = overhead** (chacune a ses handshakes TCP).

### HTTP/2 (2015-présent)

**HTTP/2** = "Multiplexing sur une seule connexion"

#### Avantages

```
HTTP/2 (1 connexion, multiplexed) :
  ├─ Stream 1 : index.html (1 MB)
  ├─ Stream 2 : style.css (100 KB)      ← En même temps!
  ├─ Stream 3 : app.js (500 KB)         ← En même temps!
  └─ Stream 4 : image.png (2 MB)        ← En même temps!
  
Total : ~2 secondes (les 4 fichiers en parallèle)
        MAIS une seule connexion TCP
```

#### Format Binaire

HTTP/1.1 est **textuel**, HTTP/2 est **binaire** :

```
HTTP/1.1:
GET /index.html HTTP/1.1\r\n
Host: example.com\r\n
\r\n

HTTP/2:
[Frame Header: 9 bytes]
[Frame Data: variable]
[Frame Header: 9 bytes]
[Frame Data: variable]
```

Binaire = plus compact et plus facile à parser.

#### Priorités

HTTP/2 permet de **prioriser les fichiers** :

```
Je dis au serveur :
  ├─ Priorité 1 : index.html (urgent)
  ├─ Priorité 2 : style.css (important)
  └─ Priorité 3 : image.png (peut attendre)
```

#### Server Push

HTTP/2 peut **pousser les ressources** :

```
Client : GET /index.html
Serveur répond : Voici index.html
Serveur pousse aussi : Voici style.css (je sais que tu en auras besoin)
```

### HTTP/3 (2022-présent)

**HTTP/3** = HTTP/2 sur **QUIC** au lieu de TCP.

#### Pourquoi QUIC ?

TCP a des limitations :
- **Head-of-line blocking** au niveau TCP
- **Connection setup** lent (3-way handshake)
- **Pas de migration** (si vous changez de réseau, la connexion break)

QUIC est un **protocole réseau** basé sur UDP mais avec :
- ✓ Fiabilité comme TCP
- ✓ 0-RTT (pas de handshake si connexion connue)
- ✓ Multiplexing natif
- ✓ Migration de connexion

#### Exemple QUIC 0-RTT

```
HTTP/1.1 + TCP :
  T0 : TCP Handshake (100ms)
  T1 : TLS Handshake (100ms)
  T2 : Envoyer la requête HTTP (50ms)
  T3 : Réponse (200ms)
  Total : ~450ms

HTTP/3 + QUIC :
  T0 : QUIC + TLS + HTTP en même temps (100ms)
  T1 : Réponse (200ms)
  Total : ~300ms
```

### Timeline des Versions

```
1990 : HTTP/0.9 (simple GET)
1996 : HTTP/1.0 (avec headers, pas de keep-alive)
1997 : HTTP/1.1 (keep-alive, pipelining) ← Domina 18 ans
2015 : HTTP/2 (binaire, multiplexing, server push)
2022 : HTTP/3 (sur QUIC, plus rapide)
```

### Support Actuellement

```
HTTP/1.1 : 100% des serveurs/navigateurs (fallback)
HTTP/2 : ~98% des serveurs modernes
HTTP/3 : ~50% des navigateurs, ~30% des serveurs
```

### Comparaison Détaillée

| Aspect | HTTP/1.1 | HTTP/2 | HTTP/3 |
|--------|----------|--------|--------|
| **Format** | Textuel | Binaire | Binaire (QUIC) |
| **Multiplexing** | Non (6 connexions) | Oui (1 connexion) | Oui (0-RTT) |
| **Server Push** | Non | Oui | Oui |
| **Setup** | TCP (3-way) | TCP (3-way) + TLS | QUIC (0-RTT) |
| **Head-of-Line** | Oui (TCP) | Oui (TCP), non HTTP/2 | Non (QUIC) |
| **Latence** | ~450ms | ~300ms | ~150ms |

### Pour Votre Projet

**Kubernetes API Server**:
- Utilise **gRPC** (qui est sur HTTP/2)
- Bénéficie du multiplexing HTTP/2
- Communication très efficace

---

## PARTIE 2: gRPC et Protocol Buffers

*(Détail de reponses-2.md Q3 et reponses Q7)*

### Protocol Buffers (Protobuf)

**Protobuf** = Un format de sérialisation **binaire** pour structurer les données.

#### Format Textuel (JSON)

```json
{
  "name": "Alice",
  "age": 30,
  "email": "alice@example.com"
}
```

Taille : **60 bytes**

#### Format Protobuf

```
message Person {
  string name = 1;
  int32 age = 2;
  string email = 3;
}
```

Données encodées (binaire) : **20 bytes** (compressé!)

### Pourquoi Binaire est Plus Compact

**Nombre 30**:
- Texte (JSON) : "30" = 2 bytes
- Binaire (Protobuf) : 0x1E = 1 byte

### Encoding Protobuf (Détail Technique)

Protobuf utilise **variable-length encoding** :

```
message Person {
  string name = 1;    ← Field number 1
  int32 age = 2;      ← Field number 2
  string email = 3;   ← Field number 3
}

Champ 1 (string) → Tag = (1 << 3) | 2 = 0x0A
Champ 2 (int32)  → Tag = (2 << 3) | 0 = 0x10
Champ 3 (string) → Tag = (3 << 3) | 2 = 0x1A
```

**Données encodées** :

```
0x0A 05 "Alice"       ← Field 1 (string), length 5
0x10 1E                ← Field 2 (int32), value 30
0x1A 12 "alice@ex..." ← Field 3 (string), length 18
```

### Interpréter un Message Protobuf Binaire

**Binaire reçu** :
```
0x0A 05 41 6C 69 63 65 10 1E 1A 12 61 6C 69 63 65 40 ...
```

**Parseur** :
```
1. Lire 0x0A → field_number = 1, wire_type = 2 (length-delimited)
2. Lire 05 → Les 5 prochains bytes sont les données
3. Lire 41 6C 69 63 65 → "Alice"
4. Lire 10 → field_number = 2, wire_type = 0 (varint)
5. Lire 1E → 30
6. Continuer...
```

Résultat : `{"name": "Alice", "age": 30, ...}`

### Schéma Protobuf

```protobuf
syntax = "proto3";

message Pod {
  string name = 1;
  string namespace = 2;
  string phase = 3;
  int64 createdAt = 4;
  repeated Container containers = 5;
}

message Container {
  string name = 1;
  string image = 2;
  int32 memory = 3;
}
```

Le compilateur génère du code (Go, Java, Python, etc.).

### Chiffrement dans gRPC

gRPC utilise **TLS (Transport Layer Security)** pour chiffrer :

```
Application Data
     ↓
Protobuf (sérialisation binaire)
     ↓
HTTP/2 Frames (binaire)
     ↓
TLS (chiffrement)
     ↓
TCP (transport)
```

**Le chiffrement se fait au niveau TLS**, pas application.

### Comparaison : JSON vs Protobuf

**JSON** : ~500 bytes
**Protobuf** (mêmes données) : ~150 bytes

**Ratio** : Protobuf est **3-4x plus petit**.

### Avantages Protobuf

- ✓ **Compact** : 3-10x plus petit que JSON
- ✓ **Type-safe** : Types définis dans le schéma
- ✓ **Versionning** : Champs optionnels = compatibilité
- ✓ **Vitesse** : Parsing binaire très rapide
- ✗ **Lisibilité** : Binaire = pas lisible

### Kubernetes et Protobuf

```
kubectl ──→ JSON → API Server
            (lisible)

kubelet ──→ Protobuf → API Server
            (efficace)
```

### Workflow complet gRPC + Protobuf

**1. Définir le service**:

```protobuf
service Kubernetes {
  rpc ListPods (Namespace) returns (PodList);
}

message Namespace {
  string name = 1;
}

message PodList {
  repeated Pod pods = 1;
}
```

**2. Générer le code**:

```bash
protoc --go-grpc_out=. kubernetes.proto
```

**3. Implémenter le serveur**:

```go
func (s *Server) ListPods(ctx context.Context, ns *Namespace) (*PodList, error) {
    return &PodList{Pods: [...]}, nil
}
```

**4. Client appelle**:

```go
pods, _ := client.ListPods(ctx, &Namespace{Name: "default"})
// pods est un objet Go, pas du JSON textuel
```

**5. Sous le capot**:

```
Data → Protobuf → TLS → HTTP/2 → Réseau
                         ↓
                    Reçu → TLS → Protobuf → Objet Go
```

---

## Pour Kubernetes

Kubernetes utilise **gRPC** pour :
- kubelet ↔ container runtime (CRI)
- Communication interne optimisée
- Haute performance et faible latence
