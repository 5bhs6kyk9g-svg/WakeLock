# LOCK IN — Daily Philosophy Library

Prepared 4 Dec 2026 for the WakeLock / LOCK IN exploration. Research and copy only. Nothing here is implemented.

**What this is:** 88 sourced entries for the optional daily philosophy line (82 ORIGINAL, verbatim from public-domain translations or English originals; 6 PARAPHRASE, our own plain wording, labelled). Each entry is tied to one practical action in the app. This is not a quote app: one line a day, set in the editorial serif, with the action below it in the sans.

## 1. How the text was checked

- Every ORIGINAL entry except two was checked by an automated exact-match against the Project Gutenberg plain-text file of the named translation (fetched from the GITenberg mirror of the Gutenberg files, because gutenberg.org is blocked from this session's network). Whitespace was collapsed and the following were normalised before matching: Gutenberg `--` to an em dash, curly and straight quotes treated as the same, Long's `+` footnote markers and `[A]` note letters removed, Stewart's `{289}` page numbers removed. Result: 80 of 82 matched exactly. FR-04 and FR-05 sit inside Franklin's daily-scheme table, where the words are split across table cells, so they were checked by reading the table.
- `…` marks an omission. A leading `…` means the entry starts mid-sentence, and a trailing `…` means the sentence goes on. Every fragment between ellipses is verbatim.
- **Before release:** spot-check each entry once against the Gutenberg HTML page or an archive.org scan of the printed edition. Also confirm that Gutenberg #8438 is the Chase translation (the file names no translator; see AR-01 to AR-04).
- Book and section references follow the translator's own numbering. Long's Encheiridion numbering differs slightly from modern editions after ch. 48; the entries note where.

## 2. Licensing recommendation

**Rule: ship only translations whose translator died before 1 January 1955, or English originals by authors who died before 1955.** Such texts are public domain in Australia, where the owner and pricing are based, and also in the US, the EU/UK (life + 70: anyone who died before 1956 is out of copyright in 2026) and almost everywhere else.

- **Australia:** works by authors who died before 1 Jan 1955 stayed in the public domain when the term went from life + 50 to life + 70 on 1 Jan 2005 (AUSFTA). Anyone who died in 1955 or later is protected for life + 70.
- **US:** anything published before 1931 is public domain as of 1 Jan 2026, whoever translated it.
- The app is distributed worldwide through the App Store, so a "PD US only" translation is a real risk. Avoid them, or geo-gate them (not recommended: complexity for little gain).

| Translation | Translator died | AU | US | EU/UK | Use |
|---|---|---|---|---|---|
| Marcus Aurelius, George Long (1862) | 1879 | PD | PD | PD | **Primary** |
| Marcus Aurelius, Meric Casaubon (1634) | 1671 | PD | PD | PD | Alternative (archaic) |
| Epictetus, George Long (1877) | 1879 | PD | PD | PD | **Primary** |
| Epictetus Enchiridion, T. W. Higginson (1865) | 1911 | PD | PD | PD | **Primary** (plainer than Long) |
| Epictetus, Elizabeth Carter (1758) | 1806 | PD | PD | PD | Alternative |
| Epictetus Golden Sayings, Hastings Crossley (1903) | unconfirmed | check | PD | check | Not used |
| Seneca Dialogues and On Benefits, Aubrey Stewart (1887–89) | 1918 | PD | PD | PD | **Primary for Seneca** |
| Seneca, Roger L'Estrange (1678) | 1704 | PD | PD | PD | Alternative (loose, abridged) |
| Seneca *Moral Letters*, R. M. Gummere (Loeb 1917–25) | 1966 | **Protected until end of 2036** | PD | **Protected** | **Do not quote.** Paraphrase only |
| Seneca Dialogues, J. W. Basore (Loeb 1928–35) | check | check | mostly PD | check | Not used |
| Aristotle *NE*, D. P. Chase (1847, Everyman 1911) | 1902 | PD | PD | PD | **Primary** |
| Aristotle *NE*, F. H. Peters (1881) | check | check | PD | check | Alternative after checking |
| Aristotle *NE*, W. D. Ross (1908/1925) | 1971 | **Protected until end of 2041** | PD | **Protected** | **Do not quote** |
| Nietzsche, Thomas Common (1909–10) | 1919 | PD | PD | PD | **Primary** |
| Nietzsche, Helen Zimmern (1907) | 1934 | PD | PD | PD | **Primary** |
| Nietzsche *Dawn of Day*, J. M. Kennedy (1911) | 1918 | PD | PD | PD | Available, not used |
| Nietzsche *Human, All Too Human*, A. Harvey (1908) | 1949? | check | PD | check | Not used |
| Nietzsche *Twilight*, A. M. Ludovici (1911) | 1971 | **Protected** | PD | **Protected** | **Do not quote** |
| Nietzsche, Walter Kaufmann / R. J. Hollingdale | 1980 / 2001 | Protected | Protected | Protected | **Never** |
| Marcus Aurelius, Gregory Hays (2002) | living | Protected | Protected | Protected | **Never** (source of many viral lines) |
| Musonius Rufus, Cora Lutz (1947) | 1985 | Protected | uncertain | Protected | **Paraphrase only** |
| Laozi and Analects, James Legge (1861–91) | 1897 | PD | PD | PD | **Primary** |
| Montaigne, Charles Cotton / ed. W. C. Hazlitt (1685/1877) | 1687 / 1913 | PD | PD | PD | **Primary** |
| Cicero *On Old Age*, E. S. Shuckburgh (1900) | 1906 | PD | PD | PD | **Primary** |
| Plato, Benjamin Jowett (1871) | 1893 | PD | PD | PD | **Primary** |
| Emerson, Thoreau, Franklin, William James (English originals) | 1882, 1862, 1790, 1910 | PD | PD | PD | **Primary** |

"check" means the translator's death date could not be confirmed in this pass. Treat as not cleared.

**Edition text vs. editorial matter:** the translation is public domain, but a modern edition's notes, introductions, headings or corrections may not be. Quote only the translated sentence. Do not copy footnotes, modern introductions, or a publisher's "best quotes" selection.

**Attribution in the UI:** author, work and section, and translator, e.g. *Marcus Aurelius · Meditations V.1 · tr. George Long*. Public domain needs no permission, but a translator credit is honest and cheap. A PARAPHRASE line must say so: *After Seneca, Letters 2 · paraphrase*. Never give a paraphrase a translator credit, and never set it in quotation marks.

## 3. Editorial rules

1. **Verbatim means verbatim.** Keep the translator's spelling, archaic forms (thou, to-day, employ'd), capitals and parentheses. The only allowed changes are the typographic normalisations in section 1 and the `…` omission mark.
2. **No cherry-picking that changes the meaning.** Before using an excerpt, read the paragraph around it. If the excerpt says something the passage does not, drop it. (Examples are in section 5.)
3. **No gendered rewrites of originals.** If a translation says "a man", the quote says "a man". Do not silently change it to "a person". If a line feels exclusive for a given surface, choose another entry, or write a clearly labelled PARAPHRASE in neutral language. The product is not gender-exclusive, so rotation should favour the neutral entries.
4. **Paraphrases are plain, short, and labelled.** Write them in modern English, with no archaism and no attempt to sound ancient. Never present one as a quotation. Never paraphrase *from* a copyrighted translation (for example Hays or Gummere). Work from the sense of the original or a PD translation, in our own words.
5. **No added punctuation.** Never add an exclamation mark. Where the original has one (NI-02, NI-05), keep it, or choose another entry for calm surfaces such as the bedtime screens.
6. **One line, one action.** Every entry shows a linked behaviour, and the quote never replaces the functional information (time, status, next commitment).
7. **No pairing that implies endorsement.** The philosopher is not "recommending" the app's feature. The link from quote to action is ours, and the UI should present it as ours (for example, quote in the serif with the action below it as a separate line, not "Marcus says: block Instagram").
8. **Respect context-sensitive placement.** Sombre lines about death (MA-07) do not belong on the alarm or the lights-out screen.

## 4. Display and rotation

- Daily rotation is deterministic by date (the same line all day), with no repeat within 60 days. Within that, prefer entries whose themes match the day's state: morning/waking lines before the Desk Lock commitment, focus lines while Deep Work is scheduled, evening review lines after the last commitment.
- Home: serif, at most 3 lines on a 6.1" device at default Dynamic Type. Prefer entries of 160 characters or fewer. The 5 entries over 160 (flagged) are for an expanded or detail view only.
- Widgets and the Lock Screen: philosophy is optional and limited to entries of 90 characters or fewer (MA-02, MA-12, EP-02, EP-05, SE-03, CF-01, CF-05, MO-01, TH-01, TH-02, TH-04, EM-01, FR-04, FR-05, FR-06, SE-13 and similar). Never show philosophy in the Dynamic Island, on the blocking shield title, or on the alarm alert.
- Toggle: Settings › Daily philosophy (on/off). When it is off, the slot collapses and nothing replaces it.

## 5. Commonly misattributed or problematic: DO NOT USE as originals

| Line in circulation | Real status | Use instead |
|---|---|---|
| "We are what we repeatedly do. Excellence, then, is not an act, but a habit." | Will Durant, *The Story of Philosophy* (1926), summarising *NE* II. Not Aristotle's words. Durant's book is still in copyright. | AR-02, AR-04, AR-P1 |
| "The obstacle is the way." / "The impediment to action advances action. What stands in the way becomes the way." | A modern book title (Holiday, 2014) and the Hays (2002, copyrighted) rendering of *Meditations* V.20. | MA-17 (Long's V.20) |
| "Luck is what happens when preparation meets opportunity." | Not found in Seneca. Similar wording appears in print from the early 20th century; author unknown (Barry Popik). | None |
| "Waste no more time arguing about what a good man should be. Be one." | Modern rendering of X.16 (Hays-style; copyrighted). | MA-05 (Long's X.16) |
| "You have power over your mind — not outside events. Realize this, and you will find strength." | A modern paraphrase with no match in Long or Casaubon. Usually credited to *Meditations* without a section. | MA-10, EP-01 |
| "The happiness of your life depends upon the quality of your thoughts." | Loose modern paraphrase of V.16. | MA-08 |
| "If it is endurable, then endure it. Stop complaining." | Hays (copyrighted) rendering. | MA-10 or a labelled paraphrase |
| "What we do in life echoes in eternity." | Line from the film *Gladiator* (2000), not Marcus Aurelius. | None |
| "He who has a why to live for can bear almost any how." | A loose English form popularised through Viktor Frankl, from *Twilight of the Idols*, Maxims 12. The PD translation available (Ludovici) is still in copyright in AU/EU. | Paraphrase only, if needed |
| "That which does not kill us makes us stronger." | Genuine (*Twilight*, Maxims 8), but the common wording is not a cleared PD translation, and it is a cliché that breaks the tone guide. | None |
| "It is not that we have a short time to live, but that we waste a lot of it." | Modern or Loeb (Basore) wording of *De Brevitate* 1. Not cleared for AU. | SE-01, SE-02 (Stewart) |
| "We suffer more often in imagination than in reality." | Genuine Seneca, Letter 13, but in **Gummere's** wording (PD in the US only). | A labelled paraphrase |
| "Begin at once to live, and count each separate day as a separate life." | Genuine Seneca, Letter 101, Gummere wording (PD in the US only). | SE-P5 (paraphrase) |
| "Difficulties strengthen the mind, as labor does the body." | Widely credited to Seneca; no source located. | None |
| "First say to yourself what you would be; and then do what you have to do." | Epictetus, *Discourses* III.23, in a later translation (wording not in Long). Translator status not cleared. | EP-07 (Long) |
| "Man is not worried by real problems so much as by his imagined anxieties about real problems." | Loose modern paraphrase attributed to Epictetus. | EP-02 (Higginson) |
| "The journey of a thousand miles begins with one step." | Modern rewording of *Tao Te Ching* 64; Legge has "li". | LZ-02 |
| "Know thyself." | Delphic maxim, not Socrates or Plato as author. | None |
| "Well begun is half done." | Proverb. Aristotle cites a version as a saying (*Politics* V, *NE* I.7). Not his coinage. | PL-01 |
| "Early to bed, and early to rise, makes a man healthy, wealthy, and wise." | A proverb older than Franklin (in print by 1639). Franklin's Poor Richard repeats it. It also makes a health and wealth claim we cannot support. | None |
| "Discipline is the bridge between goals and accomplishment." | Jim Rohn (20th century, copyrighted). Not classical. | None |
| "Amor fati" as a Nietzsche quote line | Genuine concept (*Joyful Wisdom* §276), but the two words alone are not a quotation. | Not used |

**Genuine but out of context — do not use:**
- *Zarathustra* I.2 "The Academic Chairs of Virtue": "No small art is it to sleep: it is necessary for that purpose to keep awake all day." and "Ten times a day must thou overcome thyself…" These are Zarathustra **mocking** a sage who preaches sleep as the highest good. Using them as sleep advice reverses Nietzsche's meaning.
- *Walden*: "We must learn to reawaken and keep ourselves awake, not by mechanical aids…" Thoreau rejects mechanical aids, so it is unsuitable for an alarm product.
- *Joyful Wisdom* §283: "Build your cities on the slope of Vesuvius!… Live in war with your equals and with yourselves!" A militaristic tone, against the brand guide.
- *Analects* V.9: "Rotten wood cannot be carved…" Confucius scolding a student for sleeping in the daytime. Shaming; breaks the no-shame rule.
- *Meditations* V.1 beyond the first two sentences ("…thou lovest not thyself…") turns toward reproach. Keep to MA-01 and MA-02.

## 6. Library

Grouped by author. Each entry lists: ID · type, the text, the source (work and section, translator and year, Gutenberg URL), copyright status, themes, length in characters, the linked in-app behaviour, and notes where needed.

### Marcus Aurelius

**MA-01** · ORIGINAL

> In the morning when thou risest unwillingly, let this thought be present,—I am rising to the work of a human being.

- Source: Meditations V.1 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: morning, waking · Length: 115 chars
- Linked behaviour: Wake: dismiss the alarm away from the bed

**MA-02** · ORIGINAL

> Or have I been made for this, to lie in the bed-clothes and keep myself warm?

- Source: Meditations V.1 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: morning, snooze · Length: 77 chars
- Linked behaviour: Wake: feet on the floor, walk to the dismissal point

**MA-03** · ORIGINAL

> Accordingly, on every occasion a man should ask himself, Is this one of the unnecessary things?

- Source: Meditations IV.24 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: attention, focus, consumption · Length: 95 chars
- Linked behaviour: Review the apps on your block list

**MA-05** · ORIGINAL

> No longer talk at all about the kind of man that a good man ought to be, but be such.

- Source: Meditations X.16 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: commitment, action · Length: 85 chars
- Linked behaviour: Start the next scheduled commitment now

**MA-06** · ORIGINAL

> Every moment think steadily as a Roman and a man to do what thou hast in hand with perfect and simple dignity …

- Source: Meditations II.5 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: focus, deep work · Length: 111 chars
- Linked behaviour: Start Deep Work with one named task
- Note: Excerpt; sentence continues. Do not cut 'as a Roman and a man'.

**MA-07** · ORIGINAL

> Do not act as if thou wert going to live ten thousand years. Death hangs over thee. While thou livest, while it is in thy power, be good.

- Source: Meditations IV.17 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: time, mortality · Length: 137 chars
- Linked behaviour: Schedule tomorrow's first commitment

**MA-08** · ORIGINAL

> Such as are thy habitual thoughts, such also will be the character of thy mind; for the soul is dyed by the thoughts.

- Source: Meditations V.16 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: attention, consumption, creation · Length: 117 chars
- Linked behaviour: Open Creator Mode instead of the feed

**MA-09** · ORIGINAL

> Let it make no difference to thee whether thou art cold or warm, if thou art doing thy duty; and whether thou art drowsy or satisfied with sleep …

- Source: Meditations VI.2 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: waking, discipline · Length: 146 chars
- Linked behaviour: Wake: no snooze; begin the morning sequence
- Note: Excerpt. The passage goes on to dying well; acceptable because the clause about sleep is literal and self-contained.

**MA-10** · ORIGINAL

> If thou art pained by any external thing, it is not this thing that disturbs thee, but thy own judgment about it.

- Source: Meditations VIII.47 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: missed commitment, composure · Length: 113 chars
- Linked behaviour: Missed commitment: choose the next action

**MA-12** · ORIGINAL

> Wipe out the imagination. Stop the pulling of the strings. Confine thyself to the present.

- Source: Meditations VII.29 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: focus, attention · Length: 90 chars
- Linked behaviour: Start Focus Lock

**MA-13** · ORIGINAL

> … it is in thy power whenever thou shalt choose to retire into thyself.

- Source: Meditations IV.3 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: solitude, wind-down · Length: 71 chars
- Linked behaviour: Wind down: phone to its charging place outside the bedroom

**MA-14** · ORIGINAL

> Look within. Within is the fountain of good, and it will ever bubble up, if thou wilt ever dig.

- Source: Meditations VII.59 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: reflection, evening review · Length: 95 chars
- Linked behaviour: Evening review

**MA-16** · ORIGINAL

> If it is not right, do not do it: if it is not true, do not say it.

- Source: Meditations XII.17 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: creation, integrity · Length: 67 chars
- Linked behaviour: Creator Mode: review before you publish

**MA-17** · ORIGINAL

> … and so that which is a hindrance is made a furtherance to an act; and that which is an obstacle on the road helps us on this road.

- Source: Meditations V.20 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: obstacles, missed commitment · Length: 132 chars
- Linked behaviour: Reschedule the missed block, do not delete it
- Note: This is the actual source behind the modern slogan 'the obstacle is the way'. Use this wording, not the slogan.

**MA-18** · ORIGINAL

> For whatever this may be, it is in thy power to do it or to say it, and do not make excuses that thou art hindered.

- Source: Meditations X.33 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: ownership, desk · Length: 115 chars
- Linked behaviour: Desk Lock: take your seat

**MA-19** · ORIGINAL

> Do not waste the remainder of thy life in thoughts about others, when thou dost not refer thy thoughts to some object of common utility.

- Source: Meditations III.4 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: social media, consumption · Length: 136 chars
- Linked behaviour: Keep feeds blocked; publish only in Creator Mode

**MA-20** · ORIGINAL

> The art of life is more like the wrestler's art than the dancer's, in respect of this, that it should stand ready and firm to meet onsets which are sudden and unexpected.

- Source: Meditations VII.61 · George Long, 1862 (d. 1879) · https://www.gutenberg.org/ebooks/15877
- Copyright: PD worldwide
- Themes: readiness, reliability · Length: 170 chars  **LONG: over 160; use on home/detail only, not widgets**
- Linked behaviour: Confirm the backup alarm is armed


### Epictetus

**EP-01** · ORIGINAL

> Of things some are in our power, and others are not.

- Source: Encheiridion 1 · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: control, environment · Length: 52 chars
- Linked behaviour: Set up what you control: alarm, block list, charger location

**EP-02** · ORIGINAL

> Men are disturbed not by things, but by the views which they take of things.

- Source: Enchiridion 5 · Thomas Wentworth Higginson, 1865 (d. 1911) · https://www.gutenberg.org/ebooks/45109
- Copyright: PD worldwide
- Themes: composure, missed commitment · Length: 76 chars
- Linked behaviour: Missed commitment: choose the next action

**EP-03** · ORIGINAL

> Seek not that the things which happen should happen as you wish; but wish the things which happen to be as they are, and you will have a tranquil flow of life.

- Source: Encheiridion 8 · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: acceptance, travel · Length: 159 chars
- Linked behaviour: Travel: confirm the new local wake time

**EP-04** · ORIGINAL

> On the occasion of every accident (event) that befalls you, remember to turn to yourself and inquire what power you have for turning it to use.

- Source: Encheiridion 10 · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: adversity, ownership · Length: 143 chars
- Linked behaviour: Choose a replacement block

**EP-05** · ORIGINAL

> Begin therefore with little things.

- Source: Enchiridion 12 · Thomas Wentworth Higginson, 1865 (d. 1911) · https://www.gutenberg.org/ebooks/45109
- Copyright: PD worldwide
- Themes: small steps, onboarding · Length: 35 chars
- Linked behaviour: Create one small commitment

**EP-06** · ORIGINAL

> In every act observe the things which come first, and those which follow it; and so proceed to the act.

- Source: Encheiridion 29 · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: planning, sleep · Length: 103 chars
- Linked behaviour: Set bedtime from tomorrow's wake time

**EP-07** · ORIGINAL

> Immediately prescribe some character and some form to yourself, which you shall observe both when you are alone and when you meet with men.

- Source: Encheiridion 33 · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: identity, commitment · Length: 139 chars
- Linked behaviour: Write your commitment in one line

**EP-08** · ORIGINAL

> … let the thing wait for you, and allow yourself a certain delay on your own part.

- Source: Encheiridion 34 · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: impulse, friction · Length: 82 chars
- Linked behaviour: Shield: wait, then return to the commitment

**EP-09** · ORIGINAL

> When you have decided that a thing ought to be done, and are doing it, never avoid being seen doing it, though the many shall form an unfavorable opinion about it.

- Source: Encheiridion 35 · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: creation, courage · Length: 163 chars  **LONG: over 160; use on home/detail only, not widgets**
- Linked behaviour: Creator Mode: publish, then leave

**EP-10** · ORIGINAL

> How long will you then still defer thinking yourself worthy of the best things …

- Source: Encheiridion 50 (Long's numbering; 50-51 in most editions) · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: procrastination, standards · Length: 80 chars
- Linked behaviour: Lock in tomorrow's schedule

**EP-12** · ORIGINAL

> Every habit and faculty is maintained and increased by the corresponding actions: the habit of walking by walking, the habit of running by running.

- Source: Discourses II.18 · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: habit, consistency · Length: 147 chars
- Linked behaviour: Keep the recurring block

**EP-13** · ORIGINAL

> If you would be a good reader, read; if a writer, write.

- Source: Discourses II.18 · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: creation, practice · Length: 56 chars
- Linked behaviour: Creator window: make one thing

**EP-14** · ORIGINAL

> Generally then if you would make anything a habit, do it; if you would not make it a habit, do not do it, but accustom yourself to do something else in place of it.

- Source: Discourses II.18 · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: habit replacement, environment · Length: 164 chars  **LONG: over 160; use on home/detail only, not widgets**
- Linked behaviour: Replace the feed with a specific task

**EP-15** · ORIGINAL

> Nothing great, said Epictetus, is produced suddenly, since not even the grape or the fig is.

- Source: Discourses I.15 · George Long, 1877 (d. 1879) · https://www.gutenberg.org/ebooks/10661
- Copyright: PD worldwide
- Themes: patience, streak broken · Length: 92 chars
- Linked behaviour: Streak reset: schedule the next one


### Seneca

**SE-01** · ORIGINAL

> We do not have a very short time assigned to us, but we lose a great deal of it …

- Source: On the Shortness of Life I · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: time · Length: 81 chars
- Linked behaviour: See today's scheduled focus time

**SE-02** · ORIGINAL

> Thus it is: we do not receive a short life, but we make it a short one, and we are not poor in days, but wasteful of them.

- Source: On the Shortness of Life I · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: time, screen time · Length: 122 chars
- Linked behaviour: Block the apps that take the most time

**SE-03** · ORIGINAL

> Life is long enough, if you know how to use it.

- Source: On the Shortness of Life II · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: time, planning · Length: 47 chars
- Linked behaviour: Plan tomorrow

**SE-05** · ORIGINAL

> … there is no such obstacle to true living as waiting, which loses to-day while it is depending on the morrow.

- Source: On the Shortness of Life IX · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: procrastination, time · Length: 110 chars
- Linked behaviour: Start the current commitment

**SE-06** · ORIGINAL

> … everything future is uncertain: live now straightway.

- Source: On the Shortness of Life IX · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: present, action · Length: 55 chars
- Linked behaviour: Begin Deep Work

**SE-07** · ORIGINAL

> … men covetously guard their property from waste, but when it comes to waste of time, they are most prodigal of that of which it would become them to be sparing.

- Source: On the Shortness of Life III · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: time, screen time · Length: 161 chars  **LONG: over 160; use on home/detail only, not widgets**
- Linked behaviour: Review this week's focus time

**SE-08** · ORIGINAL

> … nothing can take deep root in a mind which is directed to some other subject …

- Source: On the Shortness of Life VII · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: focus, deep work · Length: 80 chars
- Linked behaviour: Start Deep Work; messages held

**SE-09** · ORIGINAL

> … no one values time: they give it much more freely, as though it cost nothing.

- Source: On the Shortness of Life VIII · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: time, notifications · Length: 79 chars
- Linked behaviour: Silence notifications for this block

**SE-10** · ORIGINAL

> Many men spend their lives in exactly the same fashion, which one may call a state of restless indolence.

- Source: On Tranquillity of Mind XII · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: scrolling, consumption · Length: 105 chars
- Linked behaviour: Close the feed; Creator Mode or nothing

**SE-11** · ORIGINAL

> Men’s minds ought to have relaxation: they rise up better and more vigorous after rest.

- Source: On Tranquillity of Mind XVII · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: rest, sleep, weekend · Length: 87 chars
- Linked behaviour: Rest day: keep bedtime, relax the rest

**SE-13** · ORIGINAL

> The spirit ought to be brought up for examination daily.

- Source: On Anger III.36 · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: evening review · Length: 56 chars
- Linked behaviour: Evening review

**SE-14** · ORIGINAL

> “What bad habit of yours have you cured to-day? what vice have you checked? in what respect are you better?”

- Source: On Anger III.36 (reporting Sextius) · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: evening review · Length: 108 chars
- Linked behaviour: Evening review: one line

**SE-16** · ORIGINAL

> … when the lamp is taken out of my sight, and my wife, who knows my habit, has ceased to talk, I pass the whole day in review before myself …

- Source: On Anger III.36 · Aubrey Stewart, 1889 (d. 1918) · https://www.gutenberg.org/ebooks/64576
- Copyright: PD worldwide
- Themes: lights out, ritual · Length: 141 chars
- Linked behaviour: Lights out: review the day in the dark, without the phone

**SE-P1** · PARAPHRASE

> Claim your time back. Some is taken from you, some slips away unnoticed. Guard the rest.

- Source: Moral Letters 1.1 (paraphrase) · Paraphrase by LOCK IN; no translation quoted · -
- Copyright: Our own wording - no third-party copyright
- Themes: time · Length: 88 chars
- Linked behaviour: Review today's blocks

**SE-P2** · PARAPHRASE

> To be everywhere is to be nowhere. Stay with one thing long enough for it to take root.

- Source: Moral Letters 2.2 (paraphrase) · Paraphrase by LOCK IN · -
- Copyright: Our own wording - no third-party copyright
- Themes: focus, attention · Length: 87 chars
- Linked behaviour: Start Deep Work with one task

**SE-P4** · PARAPHRASE

> Quiet is not the absence of noise. It is a mind that does not go out to meet it.

- Source: Moral Letters 56 (paraphrase) · Paraphrase by LOCK IN · -
- Copyright: Our own wording - no third-party copyright
- Themes: focus, noise · Length: 80 chars
- Linked behaviour: Phone face down, out of reach

**SE-P5** · PARAPHRASE

> Treat each day as a complete life. Finish it on purpose.

- Source: Moral Letters 101.10 (paraphrase) · Paraphrase by LOCK IN · -
- Copyright: Our own wording - no third-party copyright
- Themes: time, evening · Length: 56 chars
- Linked behaviour: Evening review


### Musonius Rufus

**MR-P2** · PARAPHRASE

> Do something good with effort: the effort passes, the good remains. Do something shameful for pleasure: the pleasure passes, the shame remains.

- Source: Fragment preserved by Aulus Gellius, Attic Nights 16.1 (paraphrase) · Paraphrase by LOCK IN · -
- Copyright: Our own wording - no third-party copyright
- Themes: effort, temptation · Length: 143 chars
- Linked behaviour: Shield: return to the commitment


### Aristotle

**AR-01** · ORIGINAL

> … as it is not one swallow or one fine day that makes a spring, so it is not one day or a short time that makes a man blessed and happy.

- Source: Nicomachean Ethics I.7 (1098a) · D. P. Chase, 1847, Everyman rev. 1911 (d. 1902) · https://www.gutenberg.org/ebooks/8438
- Copyright: PD worldwide (translation); Everyman intro by J. A. Smith d. 1939 not used
- Themes: consistency, streaks · Length: 136 chars
- Linked behaviour: Weekly view: look at the pattern, not the day
- Note: Gutenberg #8438 names no translator; wording matches D. P. Chase (Everyman's Library, 1911). Confirm against a scan before release.

**AR-02** · ORIGINAL

> … men come to be builders, for instance, by building; harp-players, by playing on the harp: exactly so, by doing just actions we come to be just …

- Source: Nicomachean Ethics II.1 (1103a) · D. P. Chase, 1847, Everyman rev. 1911 (d. 1902) · https://www.gutenberg.org/ebooks/8438
- Copyright: PD worldwide (translation); Everyman intro by J. A. Smith d. 1939 not used
- Themes: habit, practice, creation · Length: 146 chars
- Linked behaviour: Creator window: make, do not browse
- Note: Gutenberg #8438 names no translator; wording matches D. P. Chase (Everyman's Library, 1911). Confirm against a scan before release.

**AR-04** · ORIGINAL

> So then, whether we are accustomed this way or that straight from childhood, makes not a small but an important difference, or rather I would say it makes all the difference.

- Source: Nicomachean Ethics II.1 (1103b) · D. P. Chase, 1847, Everyman rev. 1911 (d. 1902) · https://www.gutenberg.org/ebooks/8438
- Copyright: PD worldwide (translation); Everyman intro by J. A. Smith d. 1939 not used
- Themes: habit, environment · Length: 174 chars  **LONG: over 160; use on home/detail only, not widgets**
- Linked behaviour: Make the default schedule recurring
- Note: Gutenberg #8438 names no translator; wording matches D. P. Chase (Everyman's Library, 1911). Confirm against a scan before release.

**AR-P1** · PARAPHRASE

> We become what we practise. Each act makes the next one easier.

- Source: Nicomachean Ethics II.1 (paraphrase) · Paraphrase by LOCK IN · -
- Copyright: Our own wording - no third-party copyright
- Themes: habit · Length: 63 chars
- Linked behaviour: Keep the recurring block
- Note: Use this, not the Durant line (see misattributions).


### Friedrich Nietzsche

**NI-01** · ORIGINAL

> “Thou shalt become what thou art.”

- Source: The Joyful Wisdom §270 · Thomas Common, 1909-10 (d. 1919) · https://www.gutenberg.org/ebooks/52881
- Copyright: PD worldwide
- Themes: identity, commitment · Length: 34 chars
- Linked behaviour: Onboarding: state what you are working toward

**NI-02** · ORIGINAL

> To “give style” to one’s character—that is a grand and a rare art!

- Source: The Joyful Wisdom §290 · Thomas Common, 1909-10 (d. 1919) · https://www.gutenberg.org/ebooks/52881
- Copyright: PD worldwide
- Themes: character, design · Length: 66 chars
- Linked behaviour: Design your default week
- Note: Original exclamation mark retained; never add one to our own copy.

**NI-03** · ORIGINAL

> … that there should be long OBEDIENCE in the same direction …

- Source: Beyond Good and Evil §188 · Helen Zimmern, 1907 (d. 1934) · https://www.gutenberg.org/ebooks/4363
- Copyright: PD worldwide
- Themes: consistency, commitment · Length: 61 chars
- Linked behaviour: Keep the same wake time for 7 days
- Note: Zimmern capitalises OBEDIENCE (Nietzsche's emphasis). Keep it or render in small caps; do not lowercase silently.

**NI-04** · ORIGINAL

> I tell you: one must still have chaos in one, to give birth to a dancing star.

- Source: Thus Spake Zarathustra, Prologue §5 · Thomas Common, 1909-10 (d. 1919) · https://www.gutenberg.org/ebooks/1998
- Copyright: PD worldwide
- Themes: creation · Length: 78 chars
- Linked behaviour: Creator window: start

**NI-05** · ORIGINAL

> Flee, my friend, into thy solitude! I see thee deafened with the noise of the great men, and stung all over with the stings of the little ones.

- Source: Thus Spake Zarathustra I.12 'The Flies in the Market-place' · Thomas Common, 1909-10 (d. 1919) · https://www.gutenberg.org/ebooks/1998
- Copyright: PD worldwide
- Themes: noise, notifications, solitude · Length: 143 chars
- Linked behaviour: Silence notifications; start Focus Lock

**NI-06** · ORIGINAL

> With thy love, go into thine isolation, my brother, and with thy creating; and late only will justice limp after thee.

- Source: Thus Spake Zarathustra I.17 'The Way of the Creating One' · Thomas Common, 1909-10 (d. 1919) · https://www.gutenberg.org/ebooks/1998
- Copyright: PD worldwide
- Themes: creation, solitude · Length: 118 chars
- Linked behaviour: Creator Mode: publish and leave


### Laozi (attrib.)

**LZ-01** · ORIGINAL

> Action should be taken before a thing has made its appearance; order should be secured before disorder has begun.

- Source: Tao Te Ching 64 · James Legge, 1891 (d. 1897) · https://www.gutenberg.org/ebooks/216
- Copyright: PD worldwide
- Themes: environment design, prevention · Length: 113 chars
- Linked behaviour: Wind down: set up the room before you are tired

**LZ-02** · ORIGINAL

> … the journey of a thousand li commenced with a single step.

- Source: Tao Te Ching 64 · James Legge, 1891 (d. 1897) · https://www.gutenberg.org/ebooks/216
- Copyright: PD worldwide
- Themes: beginning, small steps · Length: 60 chars
- Linked behaviour: Create the first commitment

**LZ-03** · ORIGINAL

> All difficult things in the world are sure to arise from a previous state in which they were easy, and all great things from one in which they were small.

- Source: Tao Te Ching 63 · James Legge, 1891 (d. 1897) · https://www.gutenberg.org/ebooks/216
- Copyright: PD worldwide
- Themes: small steps, prevention · Length: 154 chars
- Linked behaviour: Fix the small thing tonight: charger, alarm, desk


### Confucius (Analects)

**CF-01** · ORIGINAL

> The mechanic, who wishes to do his work well, must first sharpen his tools.

- Source: Analects XV.9 · James Legge, 1861/1893 (d. 1897) · https://www.gutenberg.org/ebooks/3330
- Copyright: PD worldwide
- Themes: environment design, preparation · Length: 75 chars
- Linked behaviour: Wind down: prepare tomorrow's desk and tools

**CF-02** · ORIGINAL

> I daily examine myself on three points …

- Source: Analects I.4 (the philosopher Tsang) · James Legge, 1861/1893 (d. 1897) · https://www.gutenberg.org/ebooks/3330
- Copyright: PD worldwide
- Themes: evening review · Length: 40 chars
- Linked behaviour: Evening review

**CF-03** · ORIGINAL

> He acts before he speaks, and afterwards speaks according to his actions.

- Source: Analects II.13 · James Legge, 1861/1893 (d. 1897) · https://www.gutenberg.org/ebooks/3330
- Copyright: PD worldwide
- Themes: action, creation · Length: 73 chars
- Linked behaviour: Finish the work before posting about it

**CF-05** · ORIGINAL

> To go beyond is as wrong as to fall short.

- Source: Analects XI.15 · James Legge, 1861/1893 (d. 1897) · https://www.gutenberg.org/ebooks/3330
- Copyright: PD worldwide
- Themes: balance, rest, sleep · Length: 42 chars
- Linked behaviour: Keep the sleep target; do not extend the session


### Michel de Montaigne

**MO-01** · ORIGINAL

> When I dance, I dance; when I sleep, I sleep.

- Source: Essays III.13 'Of Experience' · Charles Cotton, 1685-86 (d. 1687), ed. W. C. Hazlitt 1877 (d. 1913) · https://www.gutenberg.org/ebooks/3600
- Copyright: PD worldwide
- Themes: presence, sleep, focus · Length: 45 chars
- Linked behaviour: Lights out: phone outside the room

**MO-02** · ORIGINAL

> The glorious masterpiece of man is to live to purpose …

- Source: Essays III.13 'Of Experience' · Charles Cotton, 1685-86 (d. 1687), ed. W. C. Hazlitt 1877 (d. 1913) · https://www.gutenberg.org/ebooks/3600
- Copyright: PD worldwide
- Themes: purpose · Length: 55 chars
- Linked behaviour: Name today's main commitment

**MO-03** · ORIGINAL

> The utility of living consists not in the length of days, but in the use of time; a man may have lived long, and yet lived but a little.

- Source: Essays I.19 (Cotton/Hazlitt numbering) · Charles Cotton, 1685-86 (d. 1687), ed. W. C. Hazlitt 1877 (d. 1913) · https://www.gutenberg.org/ebooks/3600
- Copyright: PD worldwide
- Themes: time · Length: 136 chars
- Linked behaviour: Review this week


### Ralph Waldo Emerson

**EM-01** · ORIGINAL

> Do your work, and you shall reinforce yourself.

- Source: Self-Reliance (Essays: First Series) · Original English, 1841 · https://www.gutenberg.org/ebooks/2944
- Copyright: PD worldwide
- Themes: work, identity · Length: 47 chars
- Linked behaviour: Start Deep Work


### Henry David Thoreau

**TH-01** · ORIGINAL

> Morning is when I am awake and there is a dawn in me.

- Source: Walden, 'Where I Lived, and What I Lived For' · Original English, 1854 · https://www.gutenberg.org/ebooks/205
- Copyright: PD worldwide
- Themes: morning · Length: 53 chars
- Linked behaviour: After wake: daylight, water

**TH-02** · ORIGINAL

> To be awake is to be alive.

- Source: Walden, 'Where I Lived, and What I Lived For' · Original English, 1854 · https://www.gutenberg.org/ebooks/205
- Copyright: PD worldwide
- Themes: waking · Length: 27 chars
- Linked behaviour: Wake: leave the bedroom

**TH-03** · ORIGINAL

> I went to the woods because I wished to live deliberately, to front only the essential facts of life …

- Source: Walden, 'Where I Lived, and What I Lived For' · Original English, 1854 · https://www.gutenberg.org/ebooks/205
- Copyright: PD worldwide
- Themes: deliberate living · Length: 102 chars
- Linked behaviour: Review your commitments

**TH-04** · ORIGINAL

> Our life is frittered away by detail.

- Source: Walden, 'Where I Lived, and What I Lived For' · Original English, 1854 · https://www.gutenberg.org/ebooks/205
- Copyright: PD worldwide
- Themes: attention, simplicity · Length: 37 chars
- Linked behaviour: Remove one app from the home screen

**TH-07** · ORIGINAL

> If you have built castles in the air, your work need not be lost; that is where they should be. Now put the foundations under them.

- Source: Walden, 'Conclusion' · Original English, 1854 · https://www.gutenberg.org/ebooks/205
- Copyright: PD worldwide
- Themes: planning, execution · Length: 131 chars
- Linked behaviour: Turn the plan into a scheduled block


### Benjamin Franklin

**FR-01** · ORIGINAL

> ORDER. Let all your things have their places; let each part of your business have its time.

- Source: Autobiography, the thirteen virtues (3. Order) · Original English (written 1771-90) · https://www.gutenberg.org/ebooks/148
- Copyright: PD worldwide
- Themes: environment design, schedule · Length: 91 chars
- Linked behaviour: Give the phone a fixed charging place

**FR-02** · ORIGINAL

> RESOLUTION. Resolve to perform what you ought; perform without fail what you resolve.

- Source: Autobiography (4. Resolution) · Original English (written 1771-90) · https://www.gutenberg.org/ebooks/148
- Copyright: PD worldwide
- Themes: commitment · Length: 85 chars
- Linked behaviour: Lock in tomorrow

**FR-04** · ORIGINAL

> What good shall I do this day?

- Source: Autobiography, daily scheme (5 a.m.) · Original English (written 1771-90) · https://www.gutenberg.org/ebooks/148
- Copyright: PD worldwide
- Themes: morning, intention · Length: 30 chars
- Linked behaviour: After wake: name the first task
- Note: Printed inside Franklin's daily-scheme table (text split across table cells); verified by reading the table, not by string match.

**FR-05** · ORIGINAL

> What good have I done to-day?

- Source: Autobiography, daily scheme (evening) · Original English (written 1771-90) · https://www.gutenberg.org/ebooks/148
- Copyright: PD worldwide
- Themes: evening review · Length: 29 chars
- Linked behaviour: Evening review
- Note: Printed inside Franklin's daily-scheme table (text split across table cells); verified by reading the table, not by string match.

**FR-06** · ORIGINAL

> Put things in their places.

- Source: Autobiography, daily scheme (6 p.m.) · Original English (written 1771-90) · https://www.gutenberg.org/ebooks/148
- Copyright: PD worldwide
- Themes: wind-down, environment design · Length: 27 chars
- Linked behaviour: Wind down: reset the room and desk


### Benjamin Franklin (as "Poor Richard")

**FR-07** · ORIGINAL

> dost thou love life? then do not squander time, for that is the stuff life is made of

- Source: The Way to Wealth (Poor Richard's Almanack preface, 1758) · Original English, 1758 · https://www.gutenberg.org/ebooks/43855
- Copyright: PD worldwide
- Themes: time · Length: 85 chars
- Linked behaviour: Block the apps that take the most time
- Note: Franklin's character quotes 'Poor Richard'; credit as 'Benjamin Franklin (Poor Richard)'. Capitalise 'Dost' only if marked as editorial.


### William James

**WJ-02** · ORIGINAL

> For this we must make automatic and habitual, as early as possible, as many useful actions as we can …

- Source: Talks to Teachers, ch. VIII · Original English, 1899 · https://www.gutenberg.org/ebooks/16287
- Copyright: PD worldwide
- Themes: habit, defaults · Length: 102 chars
- Linked behaviour: Accept the suggested default schedule

**WJ-03** · ORIGINAL

> … put yourself assiduously in conditions that encourage the new way; make engagements incompatible with the old …

- Source: Talks to Teachers, ch. VIII (after Bain) · Original English, 1899 · https://www.gutenberg.org/ebooks/16287
- Copyright: PD worldwide
- Themes: environment design, friction · Length: 113 chars
- Linked behaviour: Phone outside the bedroom; desk set the night before

**WJ-04** · ORIGINAL

> Seize the very first possible opportunity to act on every resolution you make …

- Source: Talks to Teachers, ch. VIII · Original English, 1899 · https://www.gutenberg.org/ebooks/16287
- Copyright: PD worldwide
- Themes: action, implementation · Length: 79 chars
- Linked behaviour: Schedule it now, while you are deciding

**WJ-05** · ORIGINAL

> Keep the faculty of effort alive in you by a little gratuitous exercise every day.

- Source: Talks to Teachers, ch. VIII · Original English, 1899 · https://www.gutenberg.org/ebooks/16287
- Copyright: PD worldwide
- Themes: effort, discipline · Length: 82 chars
- Linked behaviour: Add one small voluntary commitment

**WJ-06** · ORIGINAL

> There is no more miserable human being than one in whom nothing is habitual but indecision …

- Source: Talks to Teachers, ch. VIII · Original English, 1899 · https://www.gutenberg.org/ebooks/16287
- Copyright: PD worldwide
- Themes: decide once, defaults · Length: 92 chars
- Linked behaviour: Decide tomorrow's wake time tonight


### Cicero

**CI-01** · ORIGINAL

> We must look after our health, use moderate exercise, take just enough food and drink to recruit, but not to overload, our strength.

- Source: On Old Age (De Senectute) XI · E. S. Shuckburgh, 1900 (d. 1906) · https://www.gutenberg.org/ebooks/2808
- Copyright: PD worldwide
- Themes: body, sleep, moderation · Length: 132 chars
- Linked behaviour: Wind down: last meal, then screens off


### Plato

**PL-01** · ORIGINAL

> You know also that the beginning is the most important part of any work …

- Source: Republic II (377a-b) · Benjamin Jowett, 1871/1894 (d. 1893) · https://www.gutenberg.org/ebooks/1497
- Copyright: PD worldwide
- Themes: beginning, morning · Length: 73 chars
- Linked behaviour: Protect the first hour after waking
- Note: Socrates is speaking about the education of the young. Use only with the generic sense; do not attribute a 'morning routine' claim to Plato.

## 7. Sources consulted

- Project Gutenberg texts, via the GITenberg mirrors on GitHub: #15877 (Long, *Thoughts of Marcus Aurelius*), #2680 (Casaubon), #10661 (Long, *Selection from the Discourses of Epictetus with the Encheiridion*), #45109 (Higginson, *Enchiridion*), #871 (Crossley), #64576 (Stewart, *Minor Dialogues*), #56075 (L'Estrange), #3794 (Stewart, *On Benefits*), #8438 (*Ethics of Aristotle*, Everyman), #1998 / #52881 (Common), #4363 (Zimmern), #39955 (Kennedy), #52263 (Ludovici), #216 (Legge, *Tao Teh King*), #3330 (Legge, *Analects*), #3600 (Cotton/Hazlitt Montaigne), #2944 (Emerson), #205 (Thoreau), #148 and #43855 (Franklin), #16287 (James), #2808 (Shuckburgh), #1497 (Jowett).
- Aubrey Stewart, 1844–1918: Online Books Page / VIAF author record ("Stewart, Aubrey, 1844-1918").
- "Luck is what happens when preparation meets opportunity": Barry Popik, barrypopik.com (no evidence for Seneca; anonymous, early 20th century).
- Australian term: Copyright Act 1968 (Cth) as amended by the US Free Trade Agreement Implementation Act 2004. Life + 70 from 1 Jan 2005, not retroactive, so authors who died before 1955 remain in the public domain.
