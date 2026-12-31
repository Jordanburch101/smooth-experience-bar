# Changelog

Player-facing notes for each release. The release workflow copies the
section for the tag's version to GitHub and CurseForge, and stops if there
is none. Write for players: what they can now do or see, and what was
broken and now works. Leave out internal changes. Sections are
`### New` and `### Fixed`; skip one that would be empty.

## 1.11.1

### Fixed
- **FlareUI**: the liquid in FlareUI's XP and reputation sections now has
  square ends to match FlareUI's bar, and sits under its border, so the
  border's corners draw cleanly over it.

## 1.11.0

### New
- **FlareUI**: if you use FlareUI's XP bar, the Default Experience Bar now
  fills FlareUI's XP section with the liquid, and the Default Reputation Bar
  fills its reputation section, even as reputation moves from one half of
  FlareUI's bar to the other. FlareUI's bubble dividers stay on top.

## 1.10.1

### Fixed
- **Retail**: updated for patch 12.1.7, so the addon list no longer shows it as out of date.

## 1.10.0

### New
- **Retail**: Smooth Experience Bar now works on retail World of Warcraft
  (Midnight).
- **Renown and Friendships**: the reputation bar shows a renown faction's
  level and progress in the game's blue, and a friendship's rank (a Delve
  companion's level, say) and progress in green, instead of a standing that
  does not apply to them.

## 1.9.0

### New
- **Quest, Rested and Text Colours**: pick your own colour for completed
  quest XP, for rested XP and for the bars' text (Look section).

### Fixed
- **Rested Text**: rested XP inside the default bar is white like the rest of
  its text, so it can be read over the rested segment.
- **WoW Forever Profiles**: a character not played since 1.2 finds its old
  settings again, now that the game no longer gives a realm name.

## 1.8.0

### New
- **Reputation Bar**: the liquid in the game's reputation bar, in your
  standing's colour or any theme. Turn it on under Bars, then watch a
  faction (Show as Experience Bar in the Reputation panel).
- **Separate Bar Tracks**: the separate bar can show reputation instead of
  experience, always or from max level, with this session's gains and
  reputation per hour around it.
- **Tracked Quests Only**: count completed quest XP only for quests on your
  quest tracker (Experience section).
- **What's New**: a window with what changed, once after each update. Open
  it again with `/seb changes`.
- **Settings**: regrouped into Bars, Look, Experience and a section for
  each bar. The setup wizard has a reputation step.

### Fixed
- **Default Experience Bar**: it stays when you watch a faction, and its
  text stays clear of the gryphons.

## 1.7.0

### New
- Text sizes: make any text on the bars bigger or smaller, each on its
  own, from 50% to 200% of its usual size (which still follows the bar's
  height). Each text's size slider sits on the same row as the text: beside
  its checkbox on the separate bar, and beside the Left, Centre and Right
  Text choices on the default bar. A size is greyed out while its text is
  hidden.
- Level and Percentage: untick either to hide it on the separate bar.
- The Separate Bar settings are grouped under Size & Position, Text, Bar
  and Fade.

## 1.6.0

### New
- The default experience bar can show text on its left, in the middle and
  on its right. Pick each in the Default Experience Bar section: Time This
  Level, XP, Percentage, XP/Hour, Time to Level, Session Time, Rested, or
  Nothing. The right is empty to start with, so nothing changes until you
  choose. Untick Text Labels for just the numbers.

## 1.5.2

### New
- XP: untick it in the Separate Bar section to hide the current and max
  XP in the middle of the bar. The level and percentage stay.

## 1.5.1

### Fixed
- Segmented Bar is back: tick it in the Separate Bar section to divide
  the bar into 20 segments, like the game's experience bar. It was taken
  out in 1.4.0, so tick it again if you had it on.

## 1.5.0

### New
- Fade When Idle: the separate bar can fade away while you are just
  roaming around. Hover over it to reveal it; it also comes back when you
  gain XP, then fades again. Fade After sets how many
  seconds it waits first (10 to start with), and Faded Opacity how
  visible it stays: 0% hides it until you hover, or keep it faintly there.

## 1.4.0

### New
- Experience Bar: one setting picks where your experience shows, the same
  choice as the setup wizard: the separate bar, the default experience bar
  or both. It replaces Show Separate Bar and Use Default Experience Bar;
  your current choice carries over.
- The settings now have a section for each bar, shown while that bar is
  used. The separate bar's has its size, lock, text lines, Rounded Liquid
  and Hide Default Experience Bar.
- The default experience bar has settings of its own: Time This Level,
  XP, and the hover Tooltip. Untick Time This Level for no text on its
  left; it used to show the level there. It no longer follows the
  separate bar's Time This Level.
- Completed Quest Bar and Rested Bar: hide the completed quest XP or the
  rested XP segment, on each bar separately.
- Segmented Bar is gone from the settings, and the separate bar no longer
  has segment lines. The default experience bar keeps the game's own.
- The setup wizard shows the game's own action bars, gryphons and all,
  with the liquid in the experience bar between them.

### Fixed
- The default experience bar no longer shows your XP twice when the
  game's own XP text is set to always show. The game's text comes back if
  you untick the bar's XP.

## 1.3.0

### New
- Font: pick the font of the bar's text from the game's own fonts (Friz
  Quadrata, Arial Narrow, Morpheus or Skurri, depending on the client).
- Font Outline: untick it for text with a plain drop shadow instead of an
  outline.
- Segmented Bar: divide the separate bar into 20 segments, like the game's
  experience bar.

## 1.2.1

### Fixed
- WoW Forever: Copy Settings From now lists characters by first and last
  name and ruleset (Normal, PVP, RP, RP-PVP or Hardcore), such as
  "Hollywood Hootsman - Normal", instead of a cut-off server name.
  Characters that share a first name now get their own settings, each
  starting from the settings they had before.

## 1.2.0

### New
- Use Default Experience Bar: show the liquid and its effects inside the
  game's own experience bar too, with the time this level and your XP on
  it. Hover it for the rest: XP remaining, completed and rested XP, session
  time, time to level and XP/hour. It keeps the game's frame and moves and
  resizes with it, Edit Mode included. Turn it on in the settings or with
  `/seb skin`.
- Show Separate Bar: untick it to keep only the default experience bar's
  liquid, or keep both.
- Setup wizard: pick where the bar goes, its theme, how lively it is and
  what text it shows, each with live previews. It opens once on your
  account: for new players, and after this update for everyone else,
  starting from your current settings. Ask Me Later brings it back at the
  next login, Skip changes nothing. Open it any time with `/seb setup` or
  from the settings.

## 1.1.5

### Fixed
- WoW Forever: no more "SmoothExperienceBar has been blocked from an
  action only available to the Blizzard UI" popup after opening the
  addon's settings and then another page, such as Social.

## 1.1.4

### Fixed
- WoW Forever: the bar now recognises level 60 as max level, so it hides
  there (or shows a full bar with time played, if you keep it at max
  level).
- WoW Forever: Hide Default Experience Bar now hides the game's tracking
  bars (experience and reputation), and they stay hidden after level-ups
  and Edit Mode. Turning the option off brings back the bars the game
  wants shown.
- WoW Forever: no more errors when the game hides XP from addons during
  combat. The bar catches up as soon as the XP can be read again, and
  XP/hour counts what you earned in the meantime, level-ups included.
- WoW Forever: hidden quests no longer add to the completed quest XP.

## 1.1.3

### Fixed
- After copying another character's settings, the settings page now shows
  the copied values straight away instead of the old ones.

## 1.1.2

### New
- Settings are now saved per character, so each character can have its
  own theme, position, size and effects. Your current settings carry over
  to every character the first time it logs in.
- Copy another character's settings from the new Profile section of the
  settings page.
- Hover over a theme in the theme picker to see it on the bar straight
  away. Close the menu without picking one and the bar goes back to your
  theme.

## 1.1.1

### New
- The front of the liquid leans forward while it pours fast, then rocks
  back and settles.
- Fel, Frost, Plague and Void give off wisps of vapour from the front of
  the liquid.

### Fixed
- Pale themes such as the default and Holy no longer wash out to white
  during big XP gains, so the lightning stays visible.

## 1.1.0

### New
- The liquid has depth: slow dark pockets and bright wisps drift behind
  the magic veins, like a swirling potion.
- Light glows from inside the liquid, pulsing gently and brightening when
  you gain XP.
- Bubbles are smaller and glassier, take on the colour of the magic, and
  drift and circle along with the swirl.
- Lightning flickers in the clouds inside the liquid: faint flashes at
  rest that build into a storm with big or rapid XP gains. Turn it off
  with the new Lightning setting.
- The magic inside the liquid mixes related colours that slowly drift
  and trade places.
- New Glass setting (off by default): the bar becomes a glass tube that
  takes on the liquid's colour and lights up with its glow, XP gains,
  lightning and level-ups.
- New Rounded Liquid setting (off by default): rounds the bar's ends into
  a capsule and shades the liquid so it looks round.

## 1.0.1

### New
- The front of the liquid is smoother, with a soft glowing edge instead of
  a hard stepped line, and the magic inside reaches right up to it.
- The liquid pours more naturally: it eases into motion instead of jumping
  to full speed, and keeps flowing when several kills land in a row
  instead of pausing on each one.
- The liquid froths where it meets completed quest XP or rested XP, and
  the froth builds up as it flows in.

### Fixed
- A dark gap no longer flickers in front of the liquid while it flows into
  completed quest XP or rested XP after a big gain.
- The end of the rested XP no longer twitches backwards before the liquid
  starts to flow.
- The magic inside the liquid no longer stops short of the front while it
  pours, and the front keeps its curve and bright edge during big gains.

## 1.0.0

### New
- A lightweight standalone take on the Luxthos Experience Bar WeakAura:
  level, XP, completed quest XP, rested XP, time this level, session time,
  XP per hour and time to level.
- A settings page (`/seb`, right-click the bar, or Options > AddOns): move,
  resize and scale the bar, toggle each line of text, hide the default
  experience bar, and switch each visual effect on or off.
- A liquid fill that ripples, splashes and absorbs completed quest XP as you
  turn quests in.
- 25 themes: the original look, Class Color, Faction, Item Quality,
  Prismatic, colour themes, Outland zones and effect themes with their own
  particles.
- Runs on WoW Classic Era, TBC Anniversary and WoW Forever.
