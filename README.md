# Racine : Carnet de route (Racine: Adventure Log)

> Your adventure log for Azeroth: log in and see what you did last session and what's next. Talent planner, reminders, gold, auctions and all your characters at a glance.
>
> Ton carnet de route dans Azeroth : en te connectant, tu vois ce que tu as fait la veille et ce qui t'attend. Talents planifiés, pense-bêtes avec rappels, or, enchères et tous tes personnages d'un coup d'œil.

**English** — An adventure log for World of Warcraft: Forever that remembers your journey and tells it back, without ever revealing what you have not discovered. Memories (new zones, deaths, first times), a shareable day card, a chronicle of each day in a few sentences, and a discovery mode that hides quest lines from tooltips and quest markers from the minimap. At login: what to do now and a recap of your last play day. Plus a talent planner (click your talents in leveling order, or import a talent string), gold and progress charts, auction tracking, notes with reminders at the right moment, and all your characters at a glance. Three window styles (Parchment, Classic, Clean dark). English and French.

**Français** — Un carnet de route pour World of Warcraft: Forever qui se souvient de ton voyage et te le raconte, sans jamais rien dévoiler de ce que tu n'as pas découvert. Souvenirs (nouvelles zones, morts, premières fois), carte du jour à partager, chronique de chaque journée en quelques phrases, et un mode découverte qui retire les lignes de quête des infobulles et les repères de quête de la mini-carte. À la connexion : ce qu'il y a à faire maintenant et le bilan de ta dernière journée de jeu. Et aussi un planificateur de talents (clique tes talents dans l'ordre du leveling, ou importe une chaîne de talents), les courbes de l'or et de la progression, le suivi des enchères, des notes avec rappels au bon moment, et tous tes personnages d'un coup d'œil. Trois styles de fenêtres (Parchemin, Classique, Sombre épuré). Anglais et français.

## Onglets
Accueil · Progression · Talents · Journal · Notes · Or · Enchères · Personnages.

## Commandes en jeu
- `/rj` : ouvrir ou fermer la fenêtre (ou clic sur le bouton-arbre de la mini-carte ; clic droit : options)
- `/rj carte` (`/rj card`) : carte du jour, avec sa chronique et les journées précédentes
- `/rj carte demo` (`/rj card demo`) : journée d'exemple pour les captures, rien n'est écrit dans le journal ; `/rj carte demo en` : la même en anglais
- `/rj options` : réglages (dont le mode découverte) · `/rj log` : dernières lignes du journal · `/rj test` : exemple de nouveauté
- `/rj oublier Nom` (`/rj forget Name`) : retirer un personnage supprimé · `/rj bienvenue` (`/rj welcome`) : revoir l'assistant

## Nom technique
Nom affiché : « Racine : Carnet de route ». Le dossier et les sauvegardes gardent le nom technique `RacineJournal` : le jeu nomme les sauvegardes d'après le dossier, le renommer ferait perdre leurs données aux joueurs.

## Fichiers
- `RacineJournal.toc` : carte d'identité (interface 16001 ; `RacineJournalDB` par personnage, `RacineJournalOptions` et `RacineJournalCompte` communs au compte).
- `Locales.lua` : textes par langue (anglais de base, français) et noms des métiers.
- `Themes.lua` : styles des fenêtres (Parchemin par défaut, Classique, Sombre épuré), couleurs du texte adaptées à chaque fond.
- `Bilan.lua` : lecture du journal et bilan de la dernière journée de jeu (fonctions pures, testables hors du jeu).
- `Notifications.lua` : nouveautés mises en avant (fenêtre surgissante, halo du bouton, section de l'accueil).
- `Talents.lua` : plans de talents importés (chaîne de Blizzard) ou planifiés ; règles (paliers de 5 × (rangée − 1) points par colonne, prérequis, 51 points), ordre de leveling, vérification à la connexion, export.
- `Planificateur.lua` : arbre redessiné ; clic gauche = un rang, clic droit = retirer ; l'ordre des clics devient l'ordre de leveling.
- `Encheres.lua` : relevé des enchères à chaque visite de l'hôtel de vente, ventes et expirations vues en jeu.
- `Argent.lua` : historique de l'or par personnage et pour le compte, courbes de l'onglet Or.
- `Progression.lua` : temps de jeu, XP, quêtes et morts par niveau, XP par heure, estimation du prochain niveau.
- `Personnages.lua` : fiche de chaque personnage du compte, XP reposée estimée hors ligne.
- `Notes.lua` : notes et pense-bêtes (personnage ou compte), objets cliquables, position, rappels au bon moment.
- `Souvenirs.lua` : souvenirs (zones, morts, premières fois) et données de la carte du jour.
- `Chronique.lua` : la journée racontée en phrases (modèles dans `Locales.lua`, tournure choisie d'après la date).
- `Decouverte.lua` : mode découverte (lignes de quête des infobulles, repères de quête de la mini-carte).
- `Carte.lua` : carte du jour (résumé ou chronique, journées précédentes, copie pour Discord).
- `Album.lua` : légende proposée après une capture d'écran, reprise par la chronique (option, active par défaut).
- `Veillee.lua` : assis près d'un feu de camp, propose de relire le chapitre du jour (option, active par défaut).
- `Fenetre.lua` : fenêtre principale (portrait, barre d'XP, onglets).
- `RacineJournal.lua` : journal, sauvegarde et migrations, bouton de la mini-carte, commandes.
- `Options.lua` : panneau d'options (menu des addons du jeu, ou `/rj options`).
- `Bienvenue.lua` : assistant de premier lancement.
- `racine.tga` : icône (64×64, transparence), produite par `outils/dessiner_arbre.lua`.
- `outils/` : scripts hors jeu, exclus du paquet publié (`.pkgmeta`) : simulation de l'API, tests, arbre de talents réel d'un chasseur pour les tests.

## Format du journal
Une ligne par événement : `AAAA-MM-JJ HH:MM CODE texte`. Ce format est stable : d'autres outils peuvent le lire.
- `S` début de session : niveau, % d'XP, niveau d'objet, or, zone
- `F` fin de session : durée, quêtes (q), morts (m), or gagné, niveau d'objet
- `Z` première visite d'une zone · `D` mort (`niv12 Zone · Tueur`) · `P` première fois (`cle détail` : mort, donjon, raid, vol, monture, rare, epique) · `I` capture légendée (`Zone · légende`)
- `N` niveau · `E` équipement (ancien > nouveau (niveau d'objet)) · `T` talent (rang/max) · `A` sort appris · `M` métier
- Monnaie : `1po19pa5pc` (l'ancien format `1,19po`, sans le cuivre, reste lu)

## Sauvegarde
Le journal d'un joueur n'est jamais effacé. Pour changer le format : monter `VERSION` dans `RacineJournal.lua` et ajouter la conversion dans `MIGRATIONS`.

## Plan par niveau fourni par un autre addon (facultatif)
Si un autre addon définit la table globale `RacinePlan`, l'accueil affiche ce qui concerne le niveau actuel :

```lua
RacinePlan = {
  personnage = "Nom", classe = "HUNTER",            -- facultatifs : à qui le plan s'applique
  date = "2026-11-27", fin = 60,
  talents = { [20] = "Talent 1/2" },                -- talent à placer à chaque niveau
  maitre = { [20] = "Sorts à acheter" },            -- maître de classe, par niveau
  familier = { { de = 16, a = 21, texte = "..." } }, -- conseil par tranche de niveaux
}
```

## Tester hors du jeu
Avec Lua 5.1, depuis `outils/` :

```
lua5.1 simulation.lua .. "" frFR
lua5.1 simulation.lua .. "" enUS ldb
lua5.1 test_talents.lua ..
lua5.1 test_argent.lua ..
lua5.1 test_progression.lua ..
lua5.1 test_personnages.lua ..
lua5.1 test_notes.lua ..
```

La simulation imite l'API du jeu : elle vérifie la logique, pas l'API réelle. Toute modification se confirme ensuite en jeu.

## Licence
GPL-3.0 ou ultérieure : voir le fichier `LICENSE` (texte officiel du projet GNU). Chacun peut utiliser, modifier et republier l'addon, à condition que toute version modifiée reste sous la même licence.
