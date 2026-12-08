# Touches personnalisées

> **Associez vos propres commandes à des raccourcis clavier, sans jamais écraser un raccourci existant.**
> `ukey` vérifie chaque combinaison auprès de nixlper, de readline et de votre `~/.inputrc` avant de l'accepter.

> 🇬🇧 [English version](../feature-custom-keys.md)

---

## Commandes

| Commande | Description |
|---|---|
| `ukey add CHORD 'COMMANDE' [DESCRIPTION]` | Associer une combinaison à une commande |
| `ukey rm CHORD` | Supprimer une association personnalisée |
| `ukey list` | Tableau des raccourcis `CTRL+X` de nixlper, personnalisés et autres |
| `ukey free` | Lettres et chiffres encore libres (`I`, `M` et `H` sont omises : ce sont Tab, Entrée et Retour arrière) |

---

## Combinaisons

Une combinaison est **une lettre suivie d'un chiffre**, par exemple `F1`. L'utiliser consiste à :

1. maintenir `CTRL`, appuyer sur `X`, puis `F` (`CTRL+X CTRL+F`),
2. **relâcher** `CTRL`,
3. appuyer sur `1` (le pavé numérique fonctionne aussi).

Le chiffre est une frappe séparée car les terminaux n'envoient pas de `CTRL+1` distinct.

---

## Exemple

```bash
$ ukey add F1 'git status' 'statut court'
$ ukey add F2 'ls -lt | head'
$ ukey add D1 'echo x'
ERROR ukey add: D1 is taken: CTRL+X+D is bound to nixlper (CTRL+X+D: Display bookmarks and jump to one)
$ ukey list
SOURCE   KEYS               WHAT
nixlper  CTRL+X+A           Open the command palette
...
custom   CTRL+X+F+1         [F1] statut court — git status
$ ukey free
A: 0 1 2 3 4 5 6 7 8 9
...
```

Appuyer sur la combinaison tape la commande et l'exécute, comme les raccourcis intégrés qui ont besoin de `read` ou `fzf`.

---

## N'écrase jamais

`ukey add` lit l'état réel de readline (`bind -p`, `bind -s`, `bind -X`) et refuse une combinaison lorsque :

- la combinaison elle-même est déjà utilisée,
- la lettre seule (`CTRL+X CTRL+F`) est utilisée, car elle se déclencherait avant le chiffre,
- une séquence plus longue commençant par la combinaison est utilisée.

Le message indique à qui appartient l'association existante : nixlper, l'une de vos associations ou readline/un autre outil.

---

## Où sont stockées les associations

Elles sont dans `~/.config/nixlper/userkeys`, une ligne `CHORD|description|commande` chacune, et sont réassociées à
chaque connexion. Si une association ajoutée plus tard (par exemple par une mise à jour de nixlper) prend l'une de vos
combinaisons, votre entrée est ignorée avec un message d'erreur à la connexion au lieu de l'écraser : choisissez une
autre combinaison avec `ukey rm` puis `ukey add`.

---

## Configuration

| Paramètre | Défaut | Description |
|---|---|---|
| `NIXLPER_UKEYS_FILE` | `~/.config/nixlper/userkeys` | Fichier des associations personnalisées |
