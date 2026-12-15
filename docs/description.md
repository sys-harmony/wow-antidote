# Antidote

> 🧪 **Public beta.** Antidote works and is used in dungeons and raids, but it is still being tested on the live WoW Forever client. If something looks wrong, see _Found a problem?_ at the bottom of this page: your report helps a lot.

**Decursing for World of Warcraft: Forever, from dungeons to raids. Antidote shows you _who to cure next_ and lets you cure them with _one key_.**

It works everywhere: solo, in 5-player dungeons, in raids of up to 40, and in the open world, in and out of combat.

🇫🇷 _Version française plus bas._

## ✦ Quick start

1.  Install Antidote and log in: the grid and its button appear if your class can cure something.
2.  Bind the Antidote key: `/anti bind CTRL-D` (or any key you like).
3.  Out of combat: press the key, or click the **Quick dispel** button, until the grid is clear.
4.  In combat: click the lit squares, the first one first (left click spell 1, right click spell 2).
5.  **Alt** + drag moves the grid; `/anti` opens the options.

***

## ✦ Features

*   **Quick dispel** — a square button at the top of the grid that aims at the next player to cure. After each fight, park your cursor on it: click, click, and the whole group is cured, each click with the right spell for the debuff. It shows that spell framed in the debuff's colour, in a **golden halo** when one click is all it takes; it is grey in combat (the game forbids changing its target then: click the squares) or with nothing to cure, and its tooltip says why. It is the anchor of the block: the grid grows left and right around it with the group, so it never moves.
*   **Priority grid** — one square per group member and pet (pets always come last, on smaller squares), sorted by priority, pixel-perfect at any UI scale. Squares take the colour of the debuff you can cure (magic, curse, disease, poison). The next player to cure gets a **golden halo**; out of combat, while the Quick dispel button glows gold, their square keeps a thin golden frame, so there is only one place to click. Out-of-range players are dimmed.
*   **Smart Antidote key** — out of combat, it picks the player **and** the right spell by itself: press it a few times after a pull and the whole group is clean. A player out of line of sight is passed over for 3 seconds. In combat, it casts on the square under your mouse, on any party or raid frame you hover, or on your friendly target. With the mouse on Quick dispel, any Antidote key is a click on it; a small tooltip at the bottom right, like Decursive's, recalls what each click and key casts.
*   **Helps strangers too** — target a friendly player outside your group who has something you can cure, and a square for them appears beside the Quick dispel button, in combat too. Or just point your mouse at them and press the Antidote key. Your group always comes first, strangers make no sound, and the tooltip warns you when helping someone would flag you for PvP. You can turn the square off.
*   **A button anywhere** — `/anti macro` creates an "Antidote" macro you can drag onto any action bar button.
*   **No double dispels** — when several players of your class use Antidote, each takes a different player (preferably from their own raid group), spare ones double up on the urgent cases, and the rest only back up after a moment. No more five priests on the same target.
*   **Raid rules** — your raid leader types `/anti master on` and every Antidote of the raid uses their rules (profile, tanks, priority, skip and ignored-debuff lists), out of combat, without touching anyone's own settings. Only the raid leader or an assistant can share them, on the raid's own channel, and a player who was in a loading screen catches up afterwards.
*   **Covered groups (option, raids)** — turn it on (`/anti cover on`) and the groups another dispeller already covers stop being yours for what they cure: their squares are dimmed, and no halo or button sends you there. Your own group always stays yours; a dispeller who dies hands their group back at once, even in combat, and out of combat a debuff left more than 3 seconds comes back to you. Off by default; the raid leader can share it.
*   **Smart priorities** — crowd control (fear, sleep, polymorph...) frees healers and decursers first, raid-wide; then yourself, the tanks, the healers and the rest, your own raid group first. Tanks come from your raid leader's Main Tank marks, the Tank role or your own list: no guessing from the class. Other profiles: Classic Detox, Tank first, Custom. You can also force a player to the top, skip someone, or flag a tank.
*   **Ignored debuffs** — like Detox and Decursive, Antidote leaves harmless or unwanted debuffs alone (Dreamless Sleep, Mind Vision, Delusions of Jin'do...) and the ones that do not bother some classes (Silence on warriors and rogues, mana debuffs on players without mana, attack-speed debuffs on casters). Edit the list per class in the options. The game hides debuff names in combat, so the list works out of combat and, in combat, for debuffs already there before the fight.
*   **Mind control** — a mind-controlled group member turns red on the grid. The Quick dispel button and your usual clicks leave them alone, because the right answer depends on the boss: **Ctrl-left click** on their square (or Antidote key 3) casts your class's answer (Dispel Magic, Purge, Polymorph, Devour Magic, Fear), in combat too, and a middle click targets them. You can turn the answer off.
*   **Abolish aware** — once your Abolish Disease or Abolish Poison lands on a player, Antidote moves on to the next one for 7 seconds instead of making you cast it again for nothing.
*   **Stops your cast to dispel** — like Decursive, a click (square, key or Quick dispel button) first stops the spell you are casting, a heal half-way through for example, and dispels at once. Turn it off in the Character tab if you prefer to finish your cast.
*   **Which key?** — For two-spell classes (priest, druid, shaman), a small **1** or **2** on the square tells you which key or mouse button cures that debuff.
*   **Debuff icon (option)** — turn it on (Display tab or `/anti icons on`) and a lit square also shows the icon of its debuff, the colour as a thin frame around it, so you see what you are about to dispel. In combat the game draws it itself. Off by default.
*   **Built for Forever's combat rules** — in combat the game hides debuffs from every addon. Antidote then lets the game colour its squares itself, with **1** or **2** for the key to press, and its squares stay in priority order: the first lit square is the one to cure. Debuffs the game never hides are still followed in combat (halo, sharing, sound), incoming casts are announced, and the game itself plays a sound for the other known ones. Out of combat, Antidote's full smart mode is back.
*   **Debuffs learned together** — in combat the game only rings for debuffs it was told about before the fight. Every Antidote learns each magic, curse, disease or poison it sees on a group member out of combat (a priest learns curses for the mages) and passes it to the group's other Antidotes, so from the next fight it rings on every screen. A debuff received from others is used once two players have sent it, so one faulty client cannot make the group ring for the wrong spell. Collected debuffs are built into later versions (`/anti learned export` gives the list to send): this one already knows 20. A debuff nobody has seen out of combat yet stays silent the first time.
*   **Tooltip on the squares** — hover a square (or the button, for the next player): name, debuffs, how long the player has waited, who takes them. It shows at once just above the grid, on its left edge, like in Decursive: it covers nothing and never gets in the way of a click. In combat, when the game hides a player's debuffs, the game's own tooltip for their first debuff you can remove appears beside it.
*   **Alert sound** — Antidote rings when there is someone for you to cure (only your share when other players of your class run it), once per wave. The game's alarm clock by default; other game sounds, or your own file, can be chosen.
*   **Settings per character**, a standard options window with four tabs, sliders for the size, columns, spacing and transparency, and a **minimap button**.
*   **9 languages** — English, Deutsch, Español (España and México), Français, Italiano, Português (Brasil), Русский, 한국어, 繁體中文. Antidote follows your game's language, and `/anti lang` (or the options) switches it, to English for example.
*   **Lightweight** — no dependencies. Antidote only reads again the players whose auras changed, and `/anti status` shows its own CPU time.

## ✦ Why not a true one-button decurse in combat?

Since patch 2.0, Blizzard does not let any addon choose the target of a spell during combat, and the WoW Forever client hides aura details from addons while you fight. Antidote does everything that is allowed: it is fully automatic out of combat (Quick dispel and the Antidote key pick the player and the spell); in combat the squares show you exactly who to click, in priority order.

## ✦ Getting started

1.  Install the addon and log in. The grid appears if your class can cure something.
2.  Bind the Antidote key in _Esc > Options > Keybindings > AddOns > Antidote_, or type `/anti bind <key>`.
3.  Optional: type `/anti macro` to get an action bar button, or `/anti` to open the options.
4.  To move the grid and its button, hold **Alt** and drag (out of combat).

## ✦ Supported classes

| Class   | Spell 1                  | Spell 2                        |
| ------- | ------------------------ | ------------------------------ |
| Priest  | Dispel Magic             | Abolish Disease / Cure Disease |
| Paladin | Cleanse / Purify         |                                |
| Druid   | Remove Curse             | Abolish Poison / Cure Poison   |
| Mage    | Remove Lesser Curse      |                                |
| Shaman  | Cure Poison              | Cure Disease                   |
| Warlock | Devour Magic (Felhunter) |                                |

Spells are detected automatically. If one is not found, you can set it with `/anti spell1 <name>`.

## ✦ Commands

| Command                                                         | Effect                                             |
| --------------------------------------------------------------- | -------------------------------------------------- |
| <code>/anti</code>                                              | Options window                                     |
| <code>/anti help</code>                                         | List of commands                                   |
| <code>/anti bind &lt;key&gt;</code>                             | Bind the Antidote key (bind2 = secondary spell)    |
| <code>/anti macro [2]</code>                                    | Create the "Antidote" macro                        |
| <code>/anti profile smart\|detox\|tank\|custom</code>           | Priority profile                                   |
| <code>/anti prio\|skip\|tank add\|del\|list\|clear [name]</code> | Priority, skip and tank lists                      |
| <code>/anti master on\|off</code>                               | Share your rules with the raid (leader or assistant) |
| <code>/anti cover on\|off</code>                                | Raid: dim the groups another dispeller covers      |
| <code>/anti sync on\|off</code>                                 | Follow the raid leader's rules, or keep your own   |
| <code>/anti show\|hide\|lock\|unlock</code>                     | Grid                                               |
| <code>/anti button on\|off</code>                              | The Quick dispel button                            |
| <code>/anti icons on\|off</code>                               | The debuff's icon in lit squares                   |
| <code>/anti sound on\|off\|test</code>                          | Alert sound                                        |
| <code>/anti sound alarm\|bell\|ping\|raid</code>               | Choose the alert sound                             |
| <code>/anti learned</code>                                      | Known debuffs (seen, received, built in, waiting)  |
| <code>/anti learned share on\|off</code>                        | Exchange learned debuffs with the group            |
| <code>/anti learned export</code>                               | Copy the learned debuffs to send them to the author |
| <code>/anti ignore [add\|del &lt;name or ID&gt;\|reset]</code>     | Ignored debuffs                                    |
| <code>/anti minimap on\|off</code>                              | Minimap button                                     |
| <code>/anti copy &lt;Name - Realm&gt;</code>                      | Copy another character's settings                  |
| <code>/anti lang auto\|en\|de\|fr\|...</code>                    | Antidote's language (after a reload)               |
| <code>Alt</code> + drag                                         | Move the grid and its button                       |
| <code>/anti status</code>                                       | Diagnostics                                        |
| <code>/anti debug on\|off</code>                                | Report debuffs Antidote may have missed            |
| <code>/anti log</code>                                          | Your last clicks and the game's answers, to copy   |

## ✦ Known limitations

*   **In combat the game hides debuffs from every addon.** Antidote then lets the game colour the squares itself (in priority order): no halo, no sharing, no automatic choice until the fight ends. Decursive has the same limit.
*   **No addon may pick a spell's target in combat.** The Quick dispel button is grey in combat; keys act on what your mouse points at.
*   **Nothing can be learned in combat:** the game hides spells then. A debuff never seen out of combat is silent the first time (its square still lights up).
*   **Our choice:** a mind-controlled player gets your class's answer only on Ctrl-left click (the right answer depends on the boss).
*   **Our choice:** a debuff received from one player only waits for a second one before it rings.

The README (in the addon folder) lists them all.

## ✦ Found a problem?

This is a **beta** for WoW Forever 1.60.x. The screenshots are illustrations of the interface; in-game screenshots will follow.

Post in the comments with:

1.  **What happened**, and what you expected instead (for example: "a square stayed dark", "the grid disappeared").
2.  **Your class**, and where: solo, dungeon or raid, in or out of combat.
3.  **The output of `/anti status`**, typed right after the problem (a screenshot of the chat is fine). Its first line gives your Antidote version.
4.  **A screenshot of the problem** if you can (the grid, the button, the tooltip).
5.  If a click did not remove a debuff: type `/anti log` and paste its text. Antidote always keeps your last clicks and the game's answers, without any player name.
6.  If a debuff was not shown: turn on `/anti debug on`, play until it happens again, and copy what Antidote writes in the chat.

Every report is read, and fixes go out in the next beta. Suggestions are welcome too.

***

# 🇫🇷 Antidote (français)

> 🧪 **Bêta publique.** Antidote fonctionne et sert en donjon comme en raid, mais il est encore en test sur le vrai client WoW Forever. Si quelque chose vous semble faux, voyez _Un problème ?_ en bas de page : votre retour aide beaucoup.

**Le décurse pour World of Warcraft: Forever, du donjon au raid. Antidote vous montre _qui dissiper ensuite_ et vous permet de le faire avec _une seule touche_.**

Il fonctionne partout : en solo, en donjon à 5, en raid jusqu'à 40 et en monde ouvert, en combat comme hors combat.

## ✦ Démarrage rapide

1.  Installez Antidote et connectez-vous : la grille et son bouton apparaissent si votre classe peut dissiper quelque chose.
2.  Liez la touche Antidote : `/anti bind CTRL-D` (ou la touche de votre choix).
3.  Hors combat : appuyez sur la touche, ou cliquez le bouton **Dissipation rapide**, jusqu'à ce que la grille soit propre.
4.  En combat : cliquez les cases allumées, la première d'abord (clic gauche sort 1, clic droit sort 2).
5.  **Alt** + glisser déplace la grille ; `/anti` ouvre les options.

## ✦ Fonctionnalités

*   **Dissipation rapide** : un bouton carré en haut de la grille qui vise le prochain à dissiper. Après chaque combat, garez votre curseur dessus : clic, clic, et tout le groupe est dissipé, chaque clic avec le bon sort pour le debuff. Il montre ce sort encadré de la couleur du debuff, dans un **halo doré** quand un clic suffit ; il est grisé en combat (le jeu interdit alors de changer sa cible : cliquez les cases) ou quand il n'y a rien à dissiper, et son infobulle dit pourquoi. C'est l'ancre du bloc : la grille s'élargit à gauche et à droite autour de lui selon le groupe, il ne bouge jamais.
*   **Grille de priorité** : une case par membre du groupe et par familier (toujours en dernier, sur des cases plus petites), triée par priorité, au pixel près quelle que soit l'échelle de l'interface. Les cases prennent la couleur du debuff que vous pouvez dissiper (magie, malédiction, maladie, poison). Le prochain à dissiper a un **halo doré** ; hors combat, quand le bouton Dissipation rapide brille en doré, sa case garde un fin cadre doré : un seul endroit où cliquer. Les joueurs hors de portée sont grisés.
*   **Touche Antidote intelligente** : hors combat, elle choisit seule le joueur **et** le bon sort : quelques appuis après un combat et tout le groupe est nettoyé. Un joueur hors de ligne de vue est laissé de côté 3 secondes. En combat, elle vise la case sous votre souris, n'importe quel cadre de groupe ou de raid survolé, ou votre cible amicale. La souris sur Dissipation rapide, toute touche Antidote vaut un clic dessus ; une petite infobulle en bas à droite, comme celle de Decursive, rappelle ce que fait chaque clic et chaque touche.
*   **Aide aussi les inconnus** : ciblez un joueur amical hors de votre groupe qui a quelque chose à dissiper, et une case pour lui apparaît à côté du bouton Dissipation rapide, en combat aussi. Ou pointez-le simplement avec la souris et appuyez sur la touche Antidote. Votre groupe passe toujours en premier, les inconnus ne font pas sonner l'alerte, et l'info-bulle vous prévient quand aider quelqu'un vous marquerait en JcJ. La case est désactivable.
*   **Un bouton où vous voulez** : `/anti macro` crée une macro « Antidote » à glisser sur n'importe quel bouton de barre.
*   **Fini les dissipations en double** : quand plusieurs joueurs de votre classe utilisent Antidote, chacun prend un joueur différent (de préférence de son groupe de raid), ceux en surnombre doublent les cas urgents, et les autres ne viennent en renfort qu'après un instant. Plus jamais cinq prêtres sur la même cible.
*   **Règles du raid** : votre chef de raid tape `/anti master on` et tous les Antidote du raid utilisent ses règles (profil, tanks, listes de priorité, d'exclusion et de debuffs ignorés), hors combat, sans toucher aux réglages de chacun. Seuls le chef de raid ou un assistant peuvent les partager, sur le canal du raid, et un joueur qui était dans un écran de chargement les récupère ensuite.
*   **Groupes couverts (option, raids)** : activez-la (`/anti cover on`) et les groupes déjà couverts par un autre dissipateur ne sont plus à vous pour ce qu'il dissipe : leurs cases sont atténuées, et ni le halo ni le bouton ne vous y envoient. Votre groupe reste toujours à vous ; un dissipateur qui meurt vous rend son groupe aussitôt, même en combat, et hors combat un debuff qui traîne plus de 3 secondes vous revient. Désactivée par défaut ; le chef de raid peut la partager.
*   **Priorités intelligentes** : les contrôles (peur, sommeil, mouton...) libèrent d'abord soigneurs et décurseurs, dans tout le raid ; ensuite vous-même, les tanks, les soigneurs et le reste, votre groupe de raid d'abord. Les tanks viennent des marques « tank principal » du chef de raid, du rôle Tank ou de votre liste : aucune devinette d'après la classe. Autres profils : Detox classique, Tank d'abord, Perso. On peut aussi forcer un joueur en tête, en exclure un, ou désigner un tank.
*   **Debuffs ignorés** : comme Detox et Decursive, Antidote laisse tranquilles les debuffs sans gravité ou à garder (potions de sommeil sans rêve, Vision télépathique, la malédiction de Jin'do...) et ceux qui ne gênent pas certaines classes (Silence sur les guerriers et les voleurs, debuffs de mana sur ceux qui n'en ont pas, ralentissement d'attaque sur les lanceurs de sorts). La liste se règle par classe dans les options. Le jeu cache le nom des debuffs en combat : la liste marche hors combat et, en combat, pour les debuffs déjà là avant le combat.
*   **Contrôle mental** : un membre du groupe sous contrôle mental devient rouge sur la grille. Le bouton Dissipation rapide et vos clics habituels le laissent tranquille, car la bonne réponse dépend du boss : un **Ctrl-clic gauche** sur sa case (ou la touche Antidote 3) lance la réponse de votre classe (Dissipation de la magie, Purge, Métamorphose, Dévorer la magie, Peur), en combat aussi, et un clic milieu le cible. La réponse est désactivable.
*   **Connaît Abolir** : une fois votre Abolir maladie ou Abolir le poison posé sur un joueur, Antidote passe au suivant pendant 7 secondes au lieu de vous le faire relancer pour rien.
*   **Interrompt votre sort pour dissiper** : comme Decursive, un clic (case, touche ou bouton Dissipation rapide) interrompt d'abord le sort que vous incantez, un soin en cours par exemple, et dissipe tout de suite. Désactivable dans l'onglet Personnage si vous préférez finir votre incantation.
*   **Quelle touche ?** : pour les classes à deux sorts (prêtre, druide, chaman), un petit **1** ou **2** sur la case indique la touche ou le clic à utiliser.
*   **Icône du debuff (option)** : activez-la (onglet Affichage ou `/anti icons on`) et une case allumée montre aussi l'icône de son debuff, la couleur en fin cadre autour, pour voir ce que vous allez dissiper. En combat, c'est le jeu qui la dessine. Désactivée par défaut.
*   **Fait pour les règles de combat de Forever** : en combat, le jeu cache les debuffs à tous les addons. Antidote laisse alors le jeu colorer lui-même ses cases, avec **1** ou **2** pour la touche à utiliser, et ses cases restent rangées par priorité : la première case allumée est celle à dissiper. Les debuffs que le jeu ne cache jamais restent suivis en combat (halo, partage, son), les incantations qui arrivent sont annoncées, et le jeu joue lui-même un son pour les autres debuffs connus. Hors combat, tout le mode intelligent d'Antidote revient.
*   **Debuffs appris ensemble** : en combat, le jeu ne sonne que pour les debuffs qu'on lui a indiqués avant le combat. Chaque Antidote apprend toute magie, malédiction, maladie ou poison qu'il voit sur un membre du groupe hors combat (un prêtre apprend les malédictions pour les mages) et la transmet aux autres Antidote du groupe : dès le combat suivant, elle sonne sur tous les écrans. Un debuff reçu des autres n'est utilisé qu'une fois envoyé par deux joueurs : un seul client défaillant ne peut pas faire sonner le groupe pour un mauvais sort. Les debuffs recueillis sont intégrés aux versions suivantes (`/anti learned export` donne la liste à envoyer) : celle-ci en connaît déjà 20. Un debuff que personne n'a encore vu hors combat reste muet la première fois.
*   **Info-bulle sur les cases** : survolez une case (ou le bouton, pour le prochain joueur) : nom, debuffs, depuis combien de temps le joueur attend, qui s'en charge. Elle s'affiche tout de suite juste au-dessus de la grille, alignée sur son bord gauche, comme dans Decursive : elle ne cache rien et ne gêne jamais un clic. En combat, quand le jeu cache les debuffs d'un joueur, l'info-bulle du jeu pour son premier debuff que vous pouvez retirer s'affiche à côté.
*   **Son d'alerte** : Antidote sonne quand il y a quelqu'un à dissiper pour vous (seulement votre part quand d'autres joueurs de votre classe l'utilisent), une fois par vague. Le réveil du jeu par défaut ; d'autres sons du jeu, ou votre propre fichier, au choix.
*   **Réglages par personnage**, une fenêtre d'options standard à quatre onglets, des curseurs pour la taille, les colonnes, l'espacement et la transparence, et un **bouton sur la minicarte**.
*   **9 langues** : English, Deutsch, Español (España et México), Français, Italiano, Português (Brasil), Русский, 한국어, 繁體中文. Antidote suit la langue de votre jeu, et `/anti lang` (ou les options) permet d'en changer, pour passer en anglais par exemple.
*   **Léger** : sans dépendance. Antidote ne relit que les joueurs dont les auras ont changé, et `/anti status` affiche son propre temps de calcul.

## ✦ Pourquoi pas un vrai décurse à un bouton en combat ?

Depuis le patch 2.0, Blizzard interdit à tout addon de choisir la cible d'un sort en combat, et le client de WoW Forever cache le détail des auras aux addons pendant les combats. Antidote fait tout ce qui est permis : entièrement automatique hors combat (Dissipation rapide et la touche Antidote choisissent le joueur et le sort) ; en combat, les cases vous montrent exactement qui cliquer, dans l'ordre des priorités.

## ✦ Démarrage

1.  Installez l'addon et connectez-vous. La grille apparaît si votre classe peut dissiper quelque chose.
2.  Liez la touche Antidote dans _Échap > Options > Raccourcis > AddOns > Antidote_, ou tapez `/anti bind <touche>`.
3.  En option : `/anti macro` pour un bouton de barre, `/anti` pour les options.
4.  Pour déplacer la grille et son bouton, maintenez **Alt** et faites glisser (hors combat).

## ✦ Limites connues

*   **En combat, le jeu cache les debuffs à tous les addons.** Antidote laisse alors le jeu colorer lui-même les cases (dans l'ordre des priorités) : pas de halo, pas de partage, pas de choix automatique jusqu'à la fin du combat. Decursive a la même limite.
*   **Aucun addon ne peut choisir la cible d'un sort en combat.** Le bouton Dissipation rapide est grisé en combat ; les touches agissent sur ce que pointe votre souris.
*   **Rien ne peut s'apprendre en combat :** le jeu cache alors les sorts. Un debuff jamais vu hors combat est muet la première fois (sa case s'allume quand même).
*   **Notre choix :** un joueur sous contrôle mental ne reçoit la réponse de votre classe qu'au Ctrl-clic gauche (la bonne réponse dépend du boss).
*   **Notre choix :** un debuff reçu d'un seul joueur attend un deuxième joueur avant de sonner.

Le README (dans le dossier de l'addon) les détaille toutes.

## ✦ Un problème ?

Version **bêta** pour WoW Forever 1.60.x. Les images sont des illustrations de l'interface ; des captures en jeu suivront.

Écrivez dans les commentaires, avec :

1.  **Ce qui s'est passé**, et ce que vous attendiez (par exemple : « une case est restée éteinte », « la grille a disparu »).
2.  **Votre classe**, et où : solo, donjon ou raid, en combat ou non.
3.  **Le résultat de `/anti status`**, tapé juste après le problème (une capture du chat suffit). Sa première ligne donne votre version d'Antidote.
4.  **Une capture du problème** si possible (la grille, le bouton, l'infobulle).
5.  Si un clic n'a pas retiré un debuff : tapez `/anti log` et collez son texte. Antidote garde toujours vos derniers clics et les réponses du jeu, sans aucun nom de joueur.
6.  Si un debuff n'a pas été montré : activez `/anti debug on`, jouez jusqu'à ce que ça se reproduise, et copiez ce qu'Antidote écrit dans le chat.

Chaque retour est lu, et les corrections arrivent dans la beta suivante. Les suggestions sont bienvenues aussi.
