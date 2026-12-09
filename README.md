# PGM Lingo WoW — Traducteur de Chat Temps Réel World of Warcraft

**PGM Lingo WoW** traduit votre chat World of Warcraft en temps réel (lecture & écriture) directement dans l'interface du jeu, avec un glossaire gaming dédié (`WTB`, `WTS`, `LFM`, `HR`, `SR`, `Fear`, pièces d'or/argent/cuivre, protection des noms propres et liens d'objets cliquables).

Compatible **World of Warcraft Retail, Classic Era, Classic Anniversary, Classic Progression et Forever** (Windows 10/11).

---

## Téléchargement & Installation (1 clic)

1. Téléchargez **[PGM-Lingo-WoW-Setup.exe](https://github.com/Grim-tag/PGM-Lingo-WoW-Releases/releases/latest/download/PGM-Lingo-WoW-Setup.exe)**
2. Lancez l'installeur et **cochez les versions de WoW** sur lesquelles vous jouez (`_retail_`, `_classic_`, `_classic_era_`, `_anniversary_`, `_forever_`…).
3. Lancez World of Warcraft (ou tapez `/reload` si le jeu est déjà ouvert).

> **Mises à jour automatiques :** une fois installé, PGM Lingo WoW met automatiquement à jour le glossaire, l'add-on Lua et l'application (avec vérification cryptographique **SHA-256**).

---

## Commandes utiles en jeu

- **`/pgm config`** *(ou icône roue dentée au-dessus du chat)* : ouvrir la fenêtre d'options native Blizzard (*Traduction*, *Roleplay*, *Langue Secrète*, *Bug / Idée*).
- **`/pgm bug`** / **`/pgm idee`** : signaler un bug, une mauvaise traduction ou proposer une amélioration directement depuis le jeu.
- **`!votre message`** : envoyer un message brut en 0 ms sans traduction.
- **Clic gauche sur un pseudo** : chuchoter (MP) · **Maj + Clic** : `/who` · **Clic droit** : menu joueur · **Clic droit sur une ligne** : copier le texte.

---

## Sécurité & Conformité

- **Add-on Lua 100 % Zéro-Taint** (`hooksecurefunc` uniquement, zéro surcharge de `ChatFrame` ni de `ChatFrame1EditBox`, compatible *Midnight 12.0 / Classic 1.15.9*).
- **Aucune lecture mémoire**, aucune injection DLL, aucune automatisation de gameplay.
- **Empreintes SHA-256** publiées dans `version.json` sur chaque Release.
- Gratuit — proposé par **[Pro-Gamer](https://pro-gamer.fr)** (`pro-gamer.fr` · `pro-gamer.gg` · `gamer-pro.de`).
