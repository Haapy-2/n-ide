# HCI Research and Product-Design Principles Behind Successful Creative Writing Tools (as of Dec 2026)

Scope: principles, evidence and reasons, not product feature lists. Evidence tags: **[PR]** peer-reviewed, **[Preprint]** not peer-reviewed, **[Survey]** industry or association survey, **[Practitioner]** maker or expert opinion, **[News]** journalism. A † after a link means a canonical source cited from prior knowledge of the work and not re-fetched this session (Dec 16, 2026). Treat † items as reliable on the paper's existence and headline claim, not on exact numbers.

---

## 1. Creativity support tool (CST) principles: which apply to a novel editor?

### Takeaway
The CST canon (Resnick et al. 2005, Shneiderman 2007) boils down to four principles a novel editor can act on: easy, safe exploration (undo, history, variants), low threshold with a high ceiling, wide walls (many paths and styles), and open interchange. The field has few long-term field studies, so a solo developer gets more from a standard instrument (the Creativity Support Index) plus a multi-week diary of real serialization than from one-off lab tests.

### Cited Findings
- **[PR/workshop report, 2005]** Resnick, Myers, Nakakoji, Shneiderman, Pausch, Selker and Eisenberg list 12 design principles for creative-thinking tools: support exploration (cheap trial and error, easy backtracking); low threshold, high ceiling, wide walls; support many paths and many styles; support collaboration; support open interchange; make it as simple as possible, and maybe even simpler; choose black boxes carefully; invent things you would want to use yourself; balance user suggestions with careful observation; iterate, iterate, then iterate again; design for designers; evaluate the tools — [NSF workshop report "Design Principles for Tools to Support Creative Thinking"](https://www.cs.umd.edu/hcil/CST/Papers/designprinciples.htm)†
- **[PR, 2007]** Shneiderman's CACM article "Creativity Support Tools: Accelerating Discovery and Innovation" gives design principles that include supporting exploratory search, enabling collaboration, **providing rich history-keeping**, and designing with low thresholds, high ceilings and wide walls — [CACM 50(12), DOI 10.1145/1323688.1323689](https://doi.org/10.1145/1323688.1323689)†
- **[PR, 2019]** Frich, MacDonald Vermeulen, Remy, Biskjaer and Dalsgaard, "Mapping the Landscape of Creativity Support Tools in HCI" (CHI 2019), reviewed 143 papers from 1999–2018. They coded each tool by device, complexity, availability, maturity, phase of the creative process, user group and evaluation technique — [Crossref record](https://api.crossref.org/works/10.1145%2F3290605.3300619); [course slides summarizing method](https://cs.pomona.edu/classes/cs181dt/assets/slides/L10-CSTs.pdf). Paraphrased from memory of the abstract, not re-checked: the field has no consensus definition of a CST, and most CSTs are one-off exploratory prototypes built by the researchers themselves, which makes results hard to compare.
- **[PR, 2014]** The Creativity Support Index (CSI), from Cherry & Latulipe (ACM TOCHI 21(4)), is a psychometric survey covering six factors: Exploration, Expressiveness, Immersion, Enjoyment, Results Worth Effort and Collaboration. Each factor has agreement items, and 15 paired comparisons weight the factors by importance to the task — [DOI 10.1145/2617588](https://doi.org/10.1145/2617588)†
- **[PR, 2023]** Gero, Long and Chilton, "Social Dynamics of AI Support in Creative Writing" (CHI 2023), interviewed 20 creative writers. Whether a writer seeks help from a computer or from a peer or mentor depends on three things: what they want help with, how they perceive the support actor, and the values they hold — [paper PDF](https://iamtaolong.github.io/assets/documents/2023_SocialDynamics_CHI.pdf)

### Inferences
- How each principle maps onto a serial-novel editor:
  - **Low threshold:** the first sentence of episode 1 should be typeable within seconds of first launch, with no setup or mandatory structure.
  - **High ceiling:** speed and correctness with 300+ episodes, project-wide search and replace, multi-cursor editing.
  - **Wide walls / many paths and styles:** planners (design window, canvas) and "pantsers" (sidebar plus editor only) must both be first-class, and the app should never force a plot before an episode.
  - **Rich history-keeping and exploration:** snapshots, diffs, and cheap "try another version" branches.
  - **Open interchange:** plain files and export.
- "Choose black boxes carefully" applies directly to AI. Opaque generation hides the process the writer is meant to own (see §3).
- The CSI's **Immersion** factor matches the "well-made paper manuscript" ideal: flow is a measurable target, not only an aesthetic one.
- Because the CST literature leans on short lab studies, a solo developer's real advantage is being their own long-term user ("invent things you would want to use yourself") and running multi-week field use with alpha testers.

### Gaps
- Not verified this session: the Frich et al. definition text and the DIS 2020 follow-up on CST evaluation methods by the same group (Crossref DOI 10.1145/3357236.3395474 appeared in results, but the title and findings were not checked).
- No published CSI scores for commercial writing apps were found, so there is no benchmark to compare 지음 against.

---

## 2. How novelists and long-form/serial writers actually work, and where tools fail them

### Takeaway
HCI studies of fiction writers consistently find that **values (authenticity, craftsmanship, enjoyment of the process) and control** shape tool use as much as productivity does. Research on web or serial writers, mostly from China and Korea and mostly outside HCI, stresses **platform and reader pressure, quota-like output, and IP-producer self-images**. I found no HCI interview study of Korean web-novel writers' software use.

### Cited Findings
- **[PR, 2023]** Writers choose support actors (peer, mentor or computer) according to the help they want, how they perceive the actor, and their values (Gero et al., 20 writers) — [CHI 2023 paper](https://iamtaolong.github.io/assets/documents/2023_SocialDynamics_CHI.pdf)
- **[PR, 2025]** Guo, Sathyanarayanan, Wang, Heer and Zhang, "From Pen to Prompt" (ACM, DOI 10.1145/3698061.3726910), ran interviews and observed sessions with 18 creative writers who regularly use AI. Writers are "intentional about how they incorporate AI," and their decisions rest on "core values, such as authenticity and craftsmanship." The authors call for "supporting transparency of these emerging writing processes" — [arXiv 2411.03137](https://arxiv.org/abs/2411.03137)
- **[PR, 2024]** Chakrabarty et al. (C&C 2024, n=30) built an interface around the Flower & Hayes cognitive process model of writing (planning, translating, reviewing). Writers asked for help in all three stages but found LLMs **more helpful for translating (drafting) and reviewing than for planning** — [arXiv 2309.12570](https://arxiv.org/abs/2309.12570)
- **[PR, CHI 2026]** A paper on micro-drama scriptwriters finds that writers must adapt to "fast-pace, audience-directed workflows" with platform feedback loops. This is the nearest HCI analogue to daily web-novel serialization — [arXiv 2602.14045](https://arxiv.org/html/2602.14045v1)
- **[PR, 2022, Korea]** A Korean interview study of web-novel writers found they describe themselves as "story sellers," "story producers" and "people who can produce IP alone" — [KoreaScience JAKO202231159703520](https://www.Koreascience.or.kr/article/JAKO202231159703520.pdf) (from a search summary; full text not read)
- **[PR/academic, China]** Research on Chinese online literature describes writers as digital labourers facing high work intensity, limited writing autonomy, and pressure to appease readers who also idolize them — [Wang & Wang manuscript, Cardiff ORCA](https://orca.cardiff.ac.uk/id/eprint/180853/1/C-Manuscript%20Wang%20%26%20Wang%20FW%20copyedits.pdf) (attributed from a search summary; the mapping of each claim to this exact paper is uncertain)
- **[News]** A Chinese web-fiction author with two assistants is still "under a lot of pressure to meet her performance quota" — [Sixth Tone, "Infinite Scroll"](https://www.sixthtone.com/news/1009828/infinite-scroll%3A-the-making-of-china%E2%80%99s-web-fiction-epics)
- **[Survey, Korea 2024 data]** The 2024 web-novel industry survey (문체부 and 한국출판문화산업진흥원; 152 CPs, 10 platforms, 800 creators, 811 readers) reports:
  - 70.8% of web-novel writers received under 5 million KRW per work ("편당"; the unit is ambiguous in the source).
  - Web-novel serialization made up 60.3% of writers' income.
  - Average 2023 annual income was 19.53 million KRW.
  - Sources: [Economist Korea](https://economist.co.kr/article/view/ecn202504160028); [Webtoon Guide](https://www.webtoonguide.com/ko/board/news04_generalnews/7775). Figures come from search summaries, so check the original report before quoting.

### Inferences
- Korean serial writers combine high output (about 5,000 characters per episode, near-daily) with low median income. Time saved and stress removed are therefore the core value proposition, but the "IP producer" self-image means they also care about owning and proving authorship (see §3).
- Writing pressure in serial fiction comes from the reader and the platform: deadlines, comments, ratings. A tool cannot remove that pressure, but it can avoid adding to it (see §6) and can make the writer's buffer visible (see Implications).
- Chakrabarty's planning finding suggests idea-generation AI is less valued by skilled writers than reviewing help. This matches the Korean finding below, where writers keep key scenes and plot decisions for themselves.

### Gaps
- I found **no peer-reviewed HCI interview or diary study of how novelists manage notes and world-building or do revision in software**, nor any on planning versus pantsing as a tool-design variable. The "planner vs pantser" split is practitioner lore, not established HCI evidence.
- I found no data on Korean web-novel writers' daily writing hours, episode buffers (비축분), or which editors they use. Search results point to the 2024 문체부 survey and a 2020 Seoul platform-labour survey that asks per-episode time, but neither original was read.
- No HCI study of Japanese (Narou) or Korean (Munpia, KakaoPage) serial writers' tools was found.

---

## 3. AI co-writing research: ownership, homogenization, skill erosion, writer attitudes, labeling

### Takeaway
The evidence lines up. (a) AI generation raises how good an individual story is rated but **reduces diversity across writers**, and pushes non-Western writers **toward Western styles**. (b) People **don't feel ownership** of AI text yet still claim authorship (the "ghostwriter effect"), and **more control means more ownership**. (c) Heavy reliance is linked to **lower recall, ownership and critical effort**. (d) Writers, including Korean web-novel writers, accept AI for **research, planning help, editing and consistency**, but resist handing over **first drafts and key scenes and plot**, citing authorship, growth and reader trust. Korean readers' suspicion of AI-written web novels is now a real social force: writers are livestreaming to prove they are human.

### Cited Findings
**Major co-writing systems and studies**
- **[PR, 2022]** CoAuthor (Lee, Liang and Yang, CHI 2022) is a dataset of 1,445 writing sessions by 63 writers using GPT-3 for creative and argumentative writing, built to study what LMs can do in collaborative writing — [arXiv 2201.06796](https://arxiv.org/abs/2201.06796)†
- **[Preprint/workshop, 2022]** Wordcraft (Google), "Creative Writing with an AI-Powered Writing Assistant: Perspectives from Professional Writers," studied 13 professional writers using a LaMDA-based editor. Writers found it useful for some tasks but struggled to get their own voice and style, and found output generic — [arXiv 2211.05030](https://arxiv.org/abs/2211.05030)†
- **[PR, 2023]** Dramatron (DeepMind, CHI 2023) generates scripts hierarchically (logline, then characters, plot, locations, dialogue) and was evaluated by 15 theatre and film professionals. They valued it for world-building and alternatives but raised concerns about originality, plagiarism and clichéd output — [arXiv 2209.14958](https://arxiv.org/abs/2209.14958)†
- **[PR, 2024]** In Chakrabarty et al., professional writers listed LLM limits: repetitive output, reliance on clichés and tropes, weak nuance and subtext, and predictable, overly moralistic endings — [arXiv 2309.12570](https://arxiv.org/abs/2309.12570)
- **[PR, 2022]** Biermann, Ma and Yoon, "From Tool to Companion: Storywriters Want AI Writers to Respect Their Personal Values and Writing Strategies" (DIS 2022, honourable mention). Storywriters want to **keep control**, especially those who value the emotional side of writing over productivity and confident writers who distrust AI. **More control raised ownership and satisfaction.** Some professionals would trade emotional value for productivity and imagined AI as a ghostwriter for their ideas — [UBC CS news](https://www.cs.ubc.ca/news/2022/06/dis-conference-paper-ubc-shows-what-writers-want-or-dont-want-ai); [UBC Science](https://science.ubc.ca/news/storytellers-want-ai-writers-respect-their-personal-values-and-writing-strategies)

**Ownership and authorship**
- **[PR, 2024]** Draxler et al., "The AI Ghostwriter Effect" (ACM TOCHI 31(2); n=30 and n=96). Users don't see themselves as owners of AI-generated text but still avoid publicly declaring AI authorship. Personalization didn't change this; **control over the model increased ownership**. Ownership tracked involvement: "the more involved participants were … the more strongly they felt that the postcards were theirs" — [arXiv 2303.03283](https://arxiv.org/abs/2303.03283); [LMU press release](https://www.lmu.de/en/newsroom/news-overview/news/who-wrote-it-the-ai-ghostwriter-effect-80ece661.html)

**Homogenization**
- **[PR, 2024]** Doshi & Hauser (Science Advances 10, eadn5290) ran an online experiment with 293 stories and 600 evaluators, where writers got 0, 1 or 5 GPT-4 ideas. AI-assisted stories were rated more creative, better written and more enjoyable, **most of all for less creative writers**, but they were **more similar to each other**. The authors call this a social dilemma: individuals gain while collective novelty shrinks — [PMC full text](https://pmc.ncbi.nlm.nih.gov/articles/PMC11244532)
- **[PR, 2024]** Padmakumar & He (ICLR 2024), "Does Writing with Language Models Reduce Content Diversity?": co-writing with an instruction-tuned model (InstructGPT) reduced diversity across essays, while the base GPT-3 model did not significantly — [arXiv 2309.05196](https://arxiv.org/abs/2309.05196)†
- **[PR, 2024]** Anderson, Shah and Kreminski (C&C 2024), "Homogenization Effects of LLMs on Human Creative Ideation": ChatGPT-assisted ideas were less semantically distinct across users — [arXiv 2402.01536](https://arxiv.org/abs/2402.01536)†
- **[PR, 2025]** Agarwal, Naaman and Vashistha (CHI 2025), with 118 Indian and US participants and GPT-4o autocomplete: AI **homogenized Indian participants' writing toward Western styles** and stripped cultural nuance, such as describing Diwali through a Western gaze. Indians gained less productivity because they had to keep correcting suggestions. Indians kept 25% of suggestions versus 19% for Americans, but edited them more — [arXiv 2409.11360](https://arxiv.org/abs/2409.11360); [Cornell Chronicle](https://news.cornell.edu/index.php/stories/2025/04/ai-suggestions-make-writing-more-generic-western)

**Cognitive offloading and skill erosion**
- **[Preprint, 2025]** Kosmyna et al. (MIT Media Lab), "Your Brain on ChatGPT": 54 participants wrote essays under LLM, search-engine or brain-only conditions, measured with EEG. The LLM group had the **lowest self-reported ownership**, could not accurately quote essays written minutes earlier, and showed the weakest neural connectivity. The authors call this "cognitive debt." It is small, not peer-reviewed, and set in education — [arXiv 2506.08872](https://arxiv.org/abs/2506.08872); [MIT project page](https://www.media.mit.edu/projects/your-brain-on-chatgpt/overview/)
- **[PR, 2025]** Lee et al. (Microsoft Research / CMU, CHI 2025) surveyed 319 knowledge workers. Higher confidence in GenAI was associated with less critical thinking, and higher self-confidence with more — [Microsoft Research publication page](https://www.microsoft.com/en-us/research/publication/the-impact-of-generative-ai-on-critical-thinking-self-reported-reductions-in-cognitive-effort-and-confidence-effects-from-a-survey-of-knowledge-workers/)†

**Writer attitude surveys**
- **[Survey, UK, Jan 2024]** Society of Authors (787 responses):
  - 86% are concerned that generative AI devalues human-made creative work.
  - 36% of translators and 26% of illustrators had already lost work to AI.
  - 43% of translators and 37% of illustrators report lower income from it.
  - Self-selected sample; only 78 translators.
  - Sources: [The Bookseller](https://thebookseller.com/news/a-third-of-translators-report-losing-work-to-generative-ai-systems-soa-survey-reveals); [European Writers' Council](https://europeanwriterscouncil.eu/soa-survey-uk-ai-2024/)
- **[Survey, US, 2023]** Authors Guild: 90% of writers say authors should be compensated if their work trains AI, and 69% think generative AI threatens their careers — [Authors Guild](https://authorsguild.org/news/ai-survey-90-percent-of-writers-believe-authors-should-be-compensated-for-ai-training-use/)
- **[Survey, US, reported Feb 2024]** Wattpad (Naver-owned) "Future of Fiction" survey of 250 US writers:
  - 79% had never used AI in their creative process.
  - 54% worried AI could harm storytelling elements such as character authenticity and diversity.
  - 43% of non-users feared lower earnings and fewer publishing opportunities.
  - About half thought AI could help with final-stage editing or cover art.
  - Source: [노컷뉴스, 2024-02-02](https://nocutnews.co.kr/news/6089292)

**Korean web-novel and webtoon context**
- **[PR, Korea 2026]** Cho Hee-jeong and Park Ki-su (한국출판학연구, 2026) ran written interviews with 8 web-novel writers who had used generative AI:
  - Some used AI only for research; others for planning and even partial drafting.
  - One tried AI first drafts and then cut back.
  - **Most hesitated to hand over first-draft writing and decisions on key scenes and plot**, citing their role as author, their growth as writers, and reader trust.
  - Source: [한국경제, 2026-12-05](https://www.hankyung.com/article/202612049894H)
- **[News, Dec 2026]** A Korean web-novel author **livestreamed three days of writing to counter suspicion that his novel was AI-generated** — [한국경제, 2026-12-05](https://www.hankyung.com/article/202612049894H)
- **[Survey, Korea]** KOCCA surveyed 1,000 webtoon writers: 33.2% had used generative AI, mostly for planning and story ideation (53.3%, first and second choices combined). In a separate report, 46.4% of webtoon businesses and 35.1% of workers named reduced creativity and homogenization as their main concern — [한국경제](https://www.hankyung.com/article/202612049894H)
- **[Survey, Korea, reported Mar 2026]** KOCCA "2025 웹툰산업 실태조사" (webtoon businesses, not web-novel writers):
  - 48% of businesses had used generative AI.
  - Reasons for not using it: objection to illegally collected training data (38.5%), fear of negative reader reaction (27.2%), third-party copyright risk (26.8%).
  - In the 2025 만화산업백서 reader survey, only **12.5% of readers** viewed AI adoption negatively. Their top expectation was faster production (43.7%).
  - Source: [머니투데이, 2026-03-11](https://www.mt.co.kr/tech/2026/03/11/2026022615064052708)
  - Contrasting anecdotes of rating-bombing once AI use is discovered: [머니투데이 "뭐야 AI로 썼어?"](https://www.mt.co.kr/tech/2026/03/11/2026022508052980108); [머니투데이 "AI 쓰면 별점테러"](https://www.mt.co.kr/tech/2026/03/12/2026031123072512467). Note the tension: surveyed reader negativity is low, but backlash against specific works found using AI is loud.
- **[News]** Korean writers doubt AI use can be detected in prose. One asked whether it is even possible to tell AI apart in text-based web novels. An industry source says there is currently no way to detect AI writing 100% — [노컷뉴스](https://nocutnews.co.kr/news/6089292); [이코노미스트](https://economist.co.kr/article/view/ecn202607280044)

**Labeling and authorship tracking**
- **[Practitioner, iA, 2023→]** iA Writer's Authorship feature:
  - Pasted AI text is shown greyed out and turns black as the writer edits or replaces it.
  - It also tracks human co-authors and a "Reference" category.
  - iA frames AI as a dialogue partner, not a ghostwriter.
  - Authorship metadata is stripped on export to Markdown, HTML, PDF and Word.
  - Sources conflict on automatic detection: iA's blog says pasted ChatGPT conversations can be recognized, while the Windows support page says marking is manual.
  - Sources: [iA "See what AI wrote"](https://ia.net/topics/see-what-ai-wrote); [iA Mac support](https://ia.net/writer/support/editor/authorship/authorship-mac); [iA Windows support](https://ia.net/writer/support/editor/authorship/authorship-windows)

### Inferences
- **Roles writers accept:** research and lookup, consistency checking, editing and proofreading, reader-perspective feedback, and some planning help (Wattpad survey, the Korean 8-writer study, Chakrabarty's "reviewing").
- **Roles writers reject or hesitate on:** generating the first draft, deciding key scenes and plot, and anything that blurs their voice (Biermann, the Korean study, Wordcraft, Chakrabarty's cliché critique).
- **Korean-specific homogenization risk:** Agarwal et al. show AI autocomplete pulls non-Western writers toward Western norms. Korean web-novel prose has its own conventions (short paragraphs, dialogue rhythm, genre idioms), so inline generation risks both genre homogenization (Doshi & Hauser) and a translated-English feel. This is a design argument against inline autocomplete in 지음.
- **Proof of human authorship is an unmet need in Korea in 2026.** Detection is unreliable, readers punish discovered AI use, and writers are resorting to livestreams. A local, tamper-evident record of how a manuscript grew (snapshots, typed versus pasted volume, time spent) is a natural fit for an app that already keeps snapshots. It also lines up with Draxler's finding that involvement drives ownership.
- **Control is the lever for ownership** (Biermann, Draxler). Any AI feature should be explicit, user-invoked and reviewable, never ambient or auto-inserted.

### Gaps
- No Korean web-novel-specific quantitative survey (large n) on AI use was found. The available figures are webtoon surveys or US/UK author surveys.
- Not verified: Sudowrite user studies; Calderwood et al. 2020 (novelists using GPT-2); Grammarly Authorship (2024) as a process-provenance precedent. All are recalled, not verified this session.
- Whether a writing-process record would be accepted as evidence by Korean platforms or readers is untested.

---

## 4. Data safety and trust: local-first, file-over-app, version history, data-loss incidents

### Takeaway
"Your work is yours, readable without us, forever" is both an ethical principle (local-first, file-over-app) and a competitive one. Writing-app data-loss incidents spread fast, rarely get clear explanations, and dominate user perception. Visible, browsable history is how tools turn invisible safety into felt trust.

### Cited Findings
- **[PR, 2019]** Kleppmann, Wiggins, van Hardenberg and McGranaghan (Ink & Switch, Onward! 2019) set out seven local-first ideals:
  1. No spinners: your work at your fingertips.
  2. Your work is not trapped on one device.
  3. The network is optional.
  4. Seamless collaboration with your colleagues.
  5. The Long Now (data outlives the software).
  6. Security and privacy by default.
  7. You retain ultimate ownership and control.
  - Source: [Ink & Switch, "Local-first software"](https://www.inkandswitch.com/local-first/)†
- **[Practitioner, 2023]** Steph Ango (Obsidian CEO), "File over app": to make digital artifacts that last, "they must be files you can control, in formats that are easy to retrieve and read," because apps are ephemeral — [stephango.com/file-over-app](https://stephango.com/file-over-app)†
- **[PR]** Shneiderman lists "rich history-keeping" as a core CST principle, and Resnick et al. stress cheap backtracking for exploration — [Shneiderman 2007](https://doi.org/10.1145/1323688.1323689)†; [Resnick et al. 2005](https://www.cs.umd.edu/hcil/CST/Papers/designprinciples.htm)†
- **[News] Incidents:**
  - Evernote confirmed a Mac bug that deleted attachments, apologized, and pointed some users to note history (a Premium feature) because automated recovery wasn't possible — [TechCrunch](https://techcrunch.com/?p=1401392)
  - A Scrivener forum thread, "Text still vanishing," has users asking for an official explanation — [L&L forum](https://forum.literatureandlatte.com/t/text-still-vanishing/37038)
  - A Ulysses user reported losing all of a book's content; a commenter notes such cases rarely reach a conclusion — [MPU Talk](https://talk.macpowerusers.com/t/anyone-seen-this-in-ulysses/37572)
  - A petition says the Poetizer app's technical failure lost "countless poems" — [change.org](https://www.change.org/p/demand-accountability-and-refunds-from-poetizer)
  - Day One apologized and gave lifetime Premium to 106 users whose journals were exposed to other accounts (privacy, not loss) — [Day One](https://dayoneapp.com/?p=2190)
- **[News, 2017]** In the Ulysses subscription backlash, a forum poster argued users would keep paying forever because their files were effectively held hostage. Lock-in of the writing itself is the core fear — [MacRumors forum](https://forums.macrumors.com/threads/mac-and-ios-writing-app-ulysses-transitions-to-subscription-model.2061019/page-2)

### Inferences
- 지음's choices already embody local-first ideals 1, 3, 5, 6 and 7: plain .md files, project.json, offline, atomic writes, snapshots. The missing piece is **communicating** this. Users can't feel atomic writes, but they can see:
  - a calm "saved" state,
  - a per-episode timeline of restorable snapshots,
  - a "this is just a folder of .md files" explanation,
  - one-click "show in Finder."
- The common thread in incidents is **no visible recovery path and no clear explanation**. A restore that is itself undoable (it snapshots before restoring), plus a public, plain-language changelog for any save-related fix, is the reputational defence.
- File-over-app also defuses pricing anger (see §8). If files stay readable and exportable without a licence, subscription complaints shrink.

### Gaps
- No peer-reviewed study was found measuring how version-history UX (Time Machine, Google Docs, Scrivener snapshots) affects user trust. The link is practitioner reasoning plus CST principles.
- No documented data-loss incident in a Korean writing tool, such as 한글 (HWP) autosave loss, was found in this session.

---

## 5. Design philosophies of successful writing apps; calm technology; progressive disclosure; modes

### Takeaway
Successful writing apps win by **subtraction and focus** (iA: typography-first reduction), a **single coherent home for long-form material** (Scrivener's founding idea), and **calm, peripheral information display**. Calm technology and progressive disclosure give principled reasons for keeping the editor quiet and pushing complexity into separate, optional surfaces. 지음's separate design window is already an instance of this.

### Cited Findings
- **[Practitioner, 2006]** iA's founding essay argues that web design is overwhelmingly typography, which is the root of iA Writer's typography-first reductionism — [iA, "The Web is All About Typography, Period"](https://ia.net/topics/the-web-is-all-about-typography-period)†
- **[Practitioner]** Literature & Latte describes itself as an independent company "founded by writers for writers." Keith Blount taught himself to code to build the tool he wanted, founded the company in 2004 and shipped Scrivener 1.0 in January 2007. It remains a small, globally distributed team based in Cornwall — [Scrivener press notes (2024)](https://www.literatureandlatte.com/wp-content/uploads/2024/10/Scrivener-Press-Notes.pdf); [About us](https://www.literatureandlatte.com/about-us)
- **[PR/Practitioner]** Calm technology (Weiser & Brown, Xerox PARC, 1995) is technology that moves between the center and the periphery of attention. Amber Case's principles include:
  - Require the smallest possible amount of attention.
  - Inform and create calm.
  - Make use of the periphery.
  - Communicate without needing to speak.
  - Work even when it fails.
  - The right amount of technology is the minimum needed.
  - Source: [calmtech.com](https://calmtech.com/)†
- **[Practitioner]** Progressive disclosure means deferring advanced or rarely used features to a secondary screen, which makes software easier to learn and less error-prone — [Nielsen Norman Group](https://www.nngroup.com/articles/progressive-disclosure/)†
- **[Practitioner]** Modes cause errors when users lose track of the current mode. Modes work when they are clearly visible, user-initiated and short-lived — [NN/g "Modes in User Interfaces"](https://www.nngroup.com/articles/modes/)†. Larry Tesler's lifelong "no modes" stance — [nomodes.com](https://www.nomodes.com/)†
- **[PR]** The Resnick et al. principle "Make it as simple as possible — and maybe even simpler" warns that feature creep raises the threshold for everyone — [Resnick et al. 2005](https://www.cs.umd.edu/hcil/CST/Papers/designprinciples.htm)†

### Inferences
- The "paper manuscript" ideal is consistent with calm technology. Character count, save state and goal progress belong in the periphery (status line, subtle), never in modal dialogs or interrupting toasts while the writer is typing.
- Focus or zen modes are modes. They should be visibly entered and exited by the user, never auto-triggered.
- Scrivener's lesson is "one place for everything about this book." 지음 splits it in two (writing window and design window), which keeps the editor calm while keeping everything in one project. The risk is fragmentation, so cross-links (for example, from a character card to the episodes it appears in) matter more than adding fields.

### Gaps
- Apple Design Award history for writing apps (e.g., whether Ulysses won in 2016 and Bear in 2017) was not verified this session.
- No sourced post-mortems were collected for abandoned writing tools (e.g., Editorially's 2014 closure). That remains a gap rather than a claim.

---

## 6. Goal and progress visualization: supportive vs punitive design

### Takeaway
Broken streaks **demotivate**, especially when highlighted. Missing one day does **not** materially hurt habit formation. People speed up as they near a goal. So: show progress toward the current episode and accumulated work, never shame missed days, and avoid engagement dark patterns.

### Cited Findings
- **[PR, JCR 2023; summarized by INSEAD]** Silverman & Barasch: people with an intact streak were more likely to continue than those with a broken one (66.23% vs 57.86% chose to repeat the activity). Persistence fell further when the broken streak was **highlighted**. The authors suggest not notifying people that their streak broke — [INSEAD Knowledge](https://knowledge.insead.edu/marketing/consumer-streaks-are-motivating-key-keeping-them-alive)
- **[PR, 2010]** Lally et al. (UCL), "How are habits formed": in real-world habit formation, missing one opportunity did not materially affect the habit-formation process — [European Journal of Social Psychology, DOI 10.1002/ejsp.674](https://doi.org/10.1002/ejsp.674)†
- **[PR, 2006]** Kivetz, Urminsky and Zheng, "The Goal-Gradient Hypothesis Resurrected": effort accelerates as people near a reward, and even illusory progress increases motivation — [Journal of Marketing Research, DOI 10.1509/jmkr.43.1.39](https://doi.org/10.1509/jmkr.43.1.39)†
- **[PR]** A study of habit-formation app users (Lift app) found such apps mostly don't support the psychological "habit" construct, yet are popular and well reviewed — [core.ac.uk PDF](https://core.ac.uk/download/79500911.pdf)
- **[PR, 2018]** Gray et al., "The Dark (Patterns) Side of UX Design" (CHI 2018), offers a taxonomy (nagging, obstruction, sneaking, interface interference, forced action) for judging engagement features — [DOI 10.1145/3173574.3174108](https://doi.org/10.1145/3173574.3174108)†
- **[Practitioner, 2026]** Smashing Magazine warns that streak systems leaning on aggressive prompts and notifications risk mental fatigue — [Smashing Magazine](https://smashingmagazine.com/2026/02/designing-streak-system-ux-psychology/)
- **[Survey/regulation, Korea, Nov 2026]** In the 2025 app-market survey (방미통위/KISA), 46.7% of users who struggled to cancel a subscription said the cancel button or menu was hard to find, and 30.3% cited ambiguous cancellation notices. Regulators are pursuing app-market dark-pattern rules — [ZDNet Korea](https://zdnet.co.kr/view?no=20261125112833)

### Inferences
- For a daily serial writer, the natural unit is "this episode toward about 5,000 characters" (goal gradient: a progress bar that fills), plus "this week's rhythm" and "buffer of finished episodes." It is not a streak counter.
- Never show a "streak broken, back to 0" state. If streaks exist at all, use forgiving designs: rest days, cumulative totals.
- No notifications from the app, in line with calm technology and the INSEAD advice. The deadline pressure already comes from the platform.
- Goal colours should never turn alarming (red) for "behind." The "paper manuscript" ideal implies neutral ink tones.

### Gaps
- No controlled HCI study was found comparing gentle and punitive goal feedback specifically in writing tools.
- Robert Boice's studies of brief, regular writing sessions (1980s–90s, academic writers) are often cited for "write daily in small sessions," but were not verified this session.

---

## 7. Accessibility for writers

### Takeaway
The evidence does not support "dyslexia fonts." What helps is **adjustable size and spacing and standard sans or roman faces**. For a native macOS app, the main accessibility work is VoiceOver labeling of custom SwiftUI and AppKit views and full keyboard operation, which also serves writers with RSI.

### Cited Findings
- **[PR, 2013]** Rello & Baeza-Yates, "Good Fonts for Dyslexia" (eye-tracking, 48 readers with dyslexia):
  - Sans serif, roman and monospaced fonts improved reading performance; italics hurt it.
  - OpenDyslexic did not improve readability.
  - Sources: [paper PDF](https://typeset.io/pdf/good-fonts-for-dyslexia-2debffz8dl.pdf); [BYU Editing Research summary](https://editingresearch.byu.edu/2020/05/28/which-fonts-are-best-for-dyslexia/)
- **[PR, 2016–2018]** OpenDyslexic did not significantly reduce reading time or fixations versus Arial or Times — [Annals of Dyslexia, PMC5629233](https://pmc.ncbi.nlm.nih.gov/articles/PMC5629233). The Dyslexie font gave no speed or accuracy benefit — [PMC5934461](https://pmc.ncbi.nlm.nih.gov/articles/PMC5934461/). Wery & Diliberto found OpenDyslexic slower and less accurate in a single-subject study — [Edutopia summary](https://www.edutopia.org/article/do-dyslexia-fonts-actually-work/)
- **[PR, 2026]** A meta-analysis of fonts for dyslexic children exists (Azzarello et al., Annals of Dyslexia 2026); its findings were not retrieved — [Strathprints PDF](https://strathprints.strath.ac.uk/97732/1/Azzarello-etal-AD-2026-Does-font-improve-reading-in-dyslexic-children-meta-analysis.pdf)

### Inferences
- Give user control over font size, line height, letter spacing and contrast theme, rather than shipping a special font. Pretendard (sans) is already a reasonable default given the sans/roman finding, though that evidence is on Latin script.
- NSTextView carries built-in VoiceOver support. The risk is custom views (canvas objects drawn as Core Animation layers, the custom sidebar, toasts), which need explicit accessibility labels and roles.
- RSI and keyboard-only use: every sidebar, snapshot and search action should be reachable without the mouse, and shortcuts should be remappable. 지음 already has a shortcut table and user overrides.

### Gaps
- No evidence was found on dyslexia and Hangul typography, or on Korean screen-reader use in writing apps.
- Rello et al.'s results on font size and line spacing for dyslexic readers ("Make it Big!", CHI 2013) were not verified this session.
- No studies were found of RSI prevalence among web-novel writers, though the high daily output makes it plausible.

---

## 8. Solo/indie developer product strategy: pricing, community, sustaining small teams, Korean market

### Takeaway
Switching a writing app from purchase to subscription without warning causes lasting anger, even when it secures the business (Ulysses, 2017). The anger centres on **paying again for past work** and **files held hostage**. Small writing-tool makers have lasted through tight focus, writer-founder credibility, and community partnerships (Scrivener and NaNoWriMo). Korean users are sensitive to subscription friction, and regulators are moving against cancellation dark patterns.

### Cited Findings
- **[News, Aug 10, 2017]** Ulysses moved to $4.99/month or $39.99/year, with a lifetime discount to $29.99/year for existing customers. Max Seelemann called it necessary "to put Ulysses' future development on a solid foundation" and the "hardest decision" of their career — [TidBITS](https://tidbits.com/2017/08/10/ulysses-writing-app-moves-to-subscription-pricing/); [MacRumors](https://www.macrumors.com/2017/08/10/ulysses-writing-app-subscription-model); [Michael Tsai roundup](https://mjtsai.com/blog/2017/08/10/ulysses-switches-to-subscription)
  - Backlash included anger at changing a paid licence to a subscription without forewarning, users saying they would go back to Scrivener, and the "files held hostage" argument — [MacRumors forum](https://forums.macrumors.com/threads/mac-and-ios-writing-app-ulysses-transitions-to-subscription-model.2061019/page-2)
  - John Gruber argued subscriptions suit truly professional, cross-platform apps like Ulysses — [Daring Fireball](https://daringfireball.net/linked/2017/08/10/ulysses-subscription-pricing)
  - ChartMogul later profiled how Ulysses "pulled off a controversial pivot" (article not read, so no claim about outcomes) — [ChartMogul](https://chartmogul.com/blog/how-ulysses-pulled-off-a-controversial-pivot-to-subscription/)
  - Per search summaries of 2017 coverage, the team reportedly spent about 1.5 person-years building the subscription system. Not checked against a primary source.
- **[Practitioner]** Literature & Latte stays independent and small, founded and led by a writer-developer — [press notes](https://www.literatureandlatte.com/wp-content/uploads/2024/10/Scrivener-Press-Notes.pdf). A reader comment on a Blount interview notes Scrivener is not subscription software, unlike Ulysses — [Syntopikon interview](https://syntopikon.substack.com/p/an-interview-with-keith-blount)
- **[Practitioner]** Literature & Latte partnered with NaNoWriMo's parent organization (Letters & Light), an example of community-based distribution for a small writing-tool company — [Goodreads blog post "Letters & Light and Literature & Latte"](https://www.goodreads.com/author_blog_posts/3317544-letters-light-and-literature-latte-the-scrivener-edition)
- **[Survey, Korea 2025]** App-market facts:
  - 68.4% of app developers named commission fees as the biggest in-app-payment problem.
  - The 2025 Korean app-market transaction volume was about 10.59 trillion KRW (+9% y/y).
  - Source: [KDI 경제정보센터](https://eiec.kdi.re.kr/policy/materialView.do?num=290129)
- **[Survey, Korea 2025]** Cancellation friction (46.7% couldn't find the cancel menu) prompted app-market dark-pattern regulation — [ZDNet Korea](https://zdnet.co.kr/view?no=20261125112833)
- **[Survey, 2024]** Bango's East Asia study: Korean consumers average 3.4 subscriptions and $363 a year, and a majority (71% per headline) want integrated subscription management — [CIO Korea](https://www.cio.com/article/3544031/)
- **[Official]** Apple's App Store Small Business Program cuts the commission to 15% for developers under $1M a year — [Apple Developer](https://developer.apple.com/app-store/small-business-program/)†

### Inferences
- At 3,000 KRW/month or 30,000 KRW/year, the subscription is cheap compared with Ulysses ($39.99/year). The trust risk is not price but **lock-in**. A credible promise defuses the main 2017 complaint:
  - "If you stop paying, your files remain plain .md, and the app still opens, reads and exports them."
  - Example: read-only or limited mode on lapse, or a perpetual-fallback licence for the version current when the subscription started.
- **Never switch early buyers from one-time to subscription.** Decide the model before launch, or grandfather early users. A clear one-step cancel also fits the 2025–26 Korean regulatory climate.
- Community: the Scrivener–NaNoWriMo precedent suggests partnering with Korean web-novel communities (writing classes, contests, platform writer programs) and offering discounts there. The solo developer's own serialization ("invent things you would want to use yourself") is credible marketing, as with Blount.
- Positioning in Korea in 2026: "a manuscript tool that keeps your writing yours and can show how you wrote it" fits current reader-trust anxieties (§3) better than an AI feature race, which incumbents and funded startups will win anyway.

### Gaps
- No reliable data was found on Korean willingness to pay for standalone desktop software, or on Korean payment-method expectations (KakaoPay, Naver Pay, Toss) for direct Mac sales outside the App Store.
- Not verified: Novelcrafter's founding, team size or business model; iA Writer's recent pricing changes; NaNoWriMo's 2025 closure and the 2024 AI-statement controversy (widely reported, but not checked in this session).
- No sourced revenue figures for any indie writing app were found.

---

## Implications for 지음

Each rule ties to evidence above. Cost: **S** about 1 day or less, **M** several days, **L** 1–2+ weeks. All must respect the project's Must-keep rules: no text-storage changes during Hangul composition, atomic writes, no main-thread blocking.

### A. Trust and data safety (highest leverage, matches priority 1 "easy to see and manage")
1. **Make safety visible, calmly.** Show a quiet, peripheral "저장됨 · 방금" state in the status line, never a modal. *Evidence:* calm technology (§5), local-first "no spinners" (§4). *Cost:* S.
2. **Per-episode snapshot timeline with undoable restore.** Restoring first snapshots the current text, so a restore can never lose work. Diff is already built. *Evidence:* Shneiderman's "rich history-keeping" and Resnick's "support exploration / easy backtracking" (§1); incidents where no recovery path existed hurt reputations (§4). *Cost:* S–M (diff exists).
3. **Explain and guarantee file-over-app.** Add a short explanation, in onboarding or Help, that a project is a normal folder of .md files plus project.json, a "Finder에서 보기" action, and a public promise that export and reading never require a licence. *Evidence:* Ango "File over app", Ink & Switch "The Long Now / ownership" (§4), Ulysses "files held hostage" complaint (§8). *Cost:* S.
4. **Integrity check on open, plus a public save-fix changelog.** Check project.json against the episode files. If something doesn't match, offer recovery from emergency backup and snapshots, and explain in plain Korean. *Evidence:* unexplained loss incidents (Evernote, Ulysses, Scrivener forums) damage trust most (§4). *Cost:* M.

### B. Authorship and provenance (a 2026 Korea-specific opportunity)
5. **Local "집필 기록" (writing-process record).** Per episode, record active writing time, characters typed versus pasted (counted only on committed text, after composition ends), and snapshot count over time. Let the writer export a summary (and optionally the snapshot trail) to show a platform or readers how the episode grew. Stays local; nothing uploaded. *Evidence:* the Korean writer livestreaming 3 days to prove non-AI authorship (Dec 2026); rating-bomb anecdotes; detection unreliable (§3); involvement drives ownership (Draxler); iA Authorship precedent. *Cost:* M (counting hooks plus a sidecar file; must not touch text storage during marked text). Keep rule: remove if no alpha tester uses the export within 60 days.
6. **(Later, optional) iA-style dimming of pasted text** until edited, with ranges stored in a sidecar, not in the .md. *Evidence:* iA Authorship (§3). *Cost:* L, with IME and performance risk. Defer until item 5 proves demand.

### C. AI posture: say no to prose generation, yes to deterministic help
7. **Don't ship inline autocomplete or continuation.** If AI is ever added, it must be opt-in, invoked explicitly, shown in a separate panel in a reviewer role (consistency, reader-perspective questions), never write into the manuscript directly, and be logged in the 집필 기록. *Evidence:* writers reject AI drafting and key-plot decisions (Korean 8-writer study, Biermann, Gero); homogenization (Doshi & Hauser, Padmakumar & He, Anderson et al.); pull toward Western norms (Agarwal CHI 2025); ownership, recall and critical-thinking costs (Kosmyna, Lee et al.); Korean reader backlash (§3). This also fits the offline, no-external-library constraint. *Cost:* the decision is free; a future AI panel would be L.
8. **Deterministic consistency helpers first.** Build an index from 설계 창 materials (character, place and item names plus aliases):
   - first and last appearance across episodes,
   - "not seen for N episodes" in the materials panel,
   - alias-aware project search.
   This is the consistency role writers *accept*, done without AI, offline and predictably. It matters for 300+ episode serials. *Evidence:* accepted roles (§3); high ceiling (§1). *Cost:* M (uses existing project search off the main thread).

### D. Goals and motivation: supportive, never punitive
9. **Goal-gradient episode bar, no streak shaming.** Show a filling bar toward the episode target (about 5,000 characters), a neutral weekly rhythm view, and cumulative totals. No "streak broken" state, no red "behind" colour, no notifications. *Evidence:* broken streaks reduce persistence, worse when highlighted (Silverman & Barasch); missing a day doesn't harm habits (Lally 2010); goal gradient (Kivetz 2006); dark-pattern taxonomy (Gray 2018) (§6). *Cost:* S (char-count goals exist; mostly presentation).
10. **"비축분" (buffer) as the serial-native metric.** Show how many finished episodes are ahead of the publish point, with a calm count in the sidebar header. This is the number that actually reduces a daily serial writer's anxiety. *Evidence:* platform and reader pressure in serial fiction (§2) is an inference; no direct study. *Cost:* S–M (needs a per-episode "published" flag in project.json, with backward-compatible decoding). Keep rule: confirm with 3+ serial writers before building.

### E. Interaction design
11. **Calm-editor audit.** No dialogs or toasts that steal focus while typing. Toasts stay in the periphery and never shift the caret. Focus mode is entered and exited only by the user and is clearly visible. *Evidence:* calm technology, modes research (§5). *Cost:* S.
12. **Planners and pantsers both first-class.** The design window and canvas stay optional and separate (progressive disclosure), and no workflow requires a plot or material before writing an episode. Cross-link materials to the episodes that mention them (shares item 8's index) rather than adding more fields. *Evidence:* "many paths and many styles," "wide walls" (§1), Scrivener's "one place" idea (§5). *Cost:* S (policy) and M (cross-links).
13. **"Try another version" of an episode or scene.** Branch from a snapshot, write the alternative, compare in the existing diff, and adopt one. The losing version stays as a snapshot, never deleted. *Evidence:* support exploration and cheap backtracking (§1). *Cost:* M.

### F. Accessibility
14. **Adjustable reading metrics, not a "dyslexia font."** Settings for font size, line height, letter spacing and a high-contrast paper theme, plus respect for macOS Increase Contrast and Reduce Motion. *Evidence:* OpenDyslexic and Dyslexie show no benefit; sans and roman fonts help (§7). *Cost:* S–M.
15. **VoiceOver and keyboard pass.** Add labels and roles to custom views (sidebar rows, snapshot list, toasts, canvas objects) and make every panel action keyboard-reachable (also for RSI). *Evidence:* §7 (practice-based). *Cost:* M.

### G. Evaluation (cheap, evidence-grade)
16. **Korean CSI questionnaire plus a 4-week serialization diary with alpha testers.** Track the Immersion and Results Worth Effort factors over time instead of relying on one-off impressions. *Evidence:* CSI (Cherry & Latulipe 2014); the CST field lacks comparable long-term evaluation (Frich 2019) (§1). *Cost:* S (questionnaire in the alpha-test guide).

### H. Business
17. **Pricing promises before pricing.** Decide the model before first sale and never convert one-time buyers to subscription. If subscribing (3,000/30,000 KRW): on lapse, files stay openable, readable and exportable (read-only or perpetual-fallback); cancellation is one obvious step in-app; early users are grandfathered. *Evidence:* Ulysses 2017 backlash ("hostage," no forewarning); Korean cancellation-friction data and dark-pattern regulation (§8). *Cost:* S (policy) to M (licence check that degrades gracefully, never touching file access).
18. **Distribution and community.** Compare the Mac App Store (15% small-business rate, familiar Korean payments) against direct sale (lower fees, but Korean payment methods are unknown and a gap). Grow through Korean web-novel writer communities, contests and classes, Scrivener–NaNoWriMo style, and through the developer's own serialization as proof. *Evidence:* §8. *Cost:* n/a (strategy).
19. **Positioning.** "작가의 원고를 지키고, 작가가 썼음을 보여주는 원고지" (keeps the manuscript safe and shows the writer wrote it). Lead with trust, plain files and the writing record, not with AI. Surveyed Korean readers are mostly not anti-AI (only 12.5% negative), but backlash against *discovered* AI use is loud, and writers want control. A trust position avoids a feature race that funded competitors will win. *Evidence:* §3 and §8. *Cost:* n/a.
