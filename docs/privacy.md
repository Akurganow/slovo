# Privacy And Security

Slovo is designed around a narrow data boundary: raw audio stays on the Mac, and
speech is recognized on the Mac. The Network column of Data Paths lists
everything Slovo sends off the Mac.

## Data Paths

| Data | Location | Network |
|---|---|---|
| Raw microphone audio | Local process memory | Never sent |
| Whisper ASR model | App-owned cache under `~/Library/Application Support/slovo/models` | Loaded from the app cache with no request, except that a tokenizer file missing from the cache, or one that cannot be loaded, is fetched from Hugging Face inside that load; the download path asks Hugging Face only when the local load fails. No request carries your Hugging Face token — see Speech Model |
| Cleanup request: the transcript; every vocabulary term, with its expansion; the language hint (the active keyboard input-source language), when macOS reports one (no setting turns it off); the cleanup model id and the writing style; when translating, the target language; a fixed session tag, `slovo-cleanup`, the same for every install, with no dictated content. A repeat after a doubtful answer adds that answer and what the check found in it, with the sentences of the transcript it concerns | Local process memory; the language hint is read at each dictation and not stored | Sent to OpenRouter for each dictation whose transcript has a non-whitespace character, when cleanup was on as the dictation's recording began, and at most twice more when the check finds the answer doubtful — see Cloud Cleanup |
| Cleanup check request: the transcript, whole and sentence by sentence; the cleanup answer; every vocabulary term, without its expansion; when translating, the target language | Local process memory | Sent to OpenRouter for Jev, a model of TypeSafe, once after each cleanup answer, unless the time for the cleanup is up — see Cloud Cleanup |
| Pronunciation request: one vocabulary term, without its expansion; the cleanup model id | The reply, how the term is said in phonetic letters, is stored beside the term | Sent to OpenRouter while cleanup is on, for each term until its pronunciation is stored, also when you do not dictate — see Cloud Cleanup |
| Vocabulary | Local SQLCipher-encrypted SQLite database | The terms only in the cleanup, check and pronunciation requests, their pronunciations in none; never logged |
| Key-scope request: `GET /api/v1/models/user`, carrying the API key and no dictated content | — | Sent to OpenRouter on each occasion listed under Cloud Cleanup |
| Cleanup answer | Local process memory and target app field | Only in the check request and in the cleanup request that follows a doubtful answer; not logged |
| OpenRouter API key | macOS Keychain | Only as the authorization header of the cleanup, check, pronunciation and key-scope requests |
| App settings (push-to-talk and translate keys, recognition language, cleanup model id, writing style, translation target, the chosen microphone's name and identifier, switches) | `UserDefaults` | Not sent, except the values the cleanup, check and pronunciation requests name |
| Update check and download | — | The GitHub update feed, hourly while **Automatically Install Updates** is on and at each **Check for Updates…** click; the release archive when the feed names a newer release — see Automatic Updates |
| Clipboard snapshot; the dictated text on the clipboard until the snapshot is put back | Local pasteboard restore path | Slovo sends neither. The dictated text is marked for this Mac only, so Universal Clipboard does not offer it to your other devices (Apple documentation, [`currentHostOnly`](https://developer.apple.com/documentation/appkit/nspasteboard/contentsoptions/currenthostonly); no published revision). Text dictated into iPhone Mirroring is not marked, because Universal Clipboard may carry it to the iPhone, so macOS can offer it to all of them. What you had copied is put back without that mark, so macOS can offer it to your other devices like any copy, even if the app it came from had kept it to this Mac |

## Keychain

The OpenRouter key is stored as a macOS Keychain generic-password item:

- `slovo` / `openrouter-api-key`

Slovo reads the key from the Keychain the first time a request needs it and
keeps it in memory. When that copy is replaced or dropped is in
[docs/architecture.md](architecture.md), "Cleanup Mechanism".

Stable code signing matters. macOS Keychain and privacy permissions use the app's
identity when deciding whether the current binary is trusted. Ad-hoc builds or
frequently changing bundle identities can cause repeated prompts.

## Local Database Encryption

The personalization database (`~/Library/Application Support/slovo/slovo.db`) is
encrypted at rest with SQLCipher. It holds hand-entered vocabulary terms and their pronunciations today;
the provisioned `corrections` table would carry fragments of dictated text, and
encryption landed before that table went live.

The key is stored nowhere. Slovo derives it on demand — at every database
connection setup — from this Mac's hardware identifier (the IOKit
`IOPlatformUUID`) through HKDF-SHA256. The Keychain is deliberately not used:
builds signed ad hoc or without a stable identity risk repeated Keychain prompts under unstable code
signing (see **Keychain** above), and a Keychain reset would orphan the database.

**Protected:** copies of the database made from this version onward that leave
this Mac — Time Machine, cloud sync, manual copies — and casual, untargeted reads
of the file by other programs on the machine.

**Deliberately not protected:**

- A targeted attack by a program written specifically against Slovo on this Mac.
  The derivation is public — open-source code plus a world-readable hardware
  identifier — so on this machine the encryption is obfuscation only; the real
  guarantee is for copies that leave the Mac.
- Active malware running with your privileges. No application-level mechanism
  defends against that.
- Physical remnants of the old plaintext file on disk after migration. APFS and
  SSDs offer no secure erase; FileVault covers that layer. There is also a brief
  named-file window: the migration puts the encrypted copy in place by exchanging
  it with the original, so a crash at that instant can leave the plaintext
  original beside the database as `slovo.db.encrypting`. Slovo deletes any such
  leftover on every launch, before it opens the database.
- Backups and copies made **before** this version. They stay plaintext wherever
  they already are: encryption applies from this version onward and cannot reach
  back into existing Time Machine snapshots or cloud backups.

Because the key comes from the hardware, the database opens only on the Mac that
created it. One copied from another Mac — or read after a logic-board
replacement — cannot be decrypted, so Slovo renames it to `slovo.db.unreadable`
beside `slovo.db` in `~/Library/Application Support/slovo/`, never reads it
again, and starts with an empty database. Slovo keeps one such file: a later
set-aside replaces an earlier `slovo.db.unreadable`. Recovery is manual. Moving
personalization to another Mac is not supported.

A database created by an earlier, pre-encryption version is re-encrypted in place
on the first launch after the update, invisibly. If re-encryption cannot complete,
that session runs on the plaintext file unchanged and the next launch retries.
The migration is **one-way**: once a build with encryption has opened the
database, older Slovo builds can no longer read it.

The feature shows no dialogs or notifications and writes no log line of its own,
so a set-aside or a migration that keeps failing is diagnosable only from what is
on disk. When the database cannot be opened, for any reason, the app writes one
fixed line with no path and no error text.

## Local Files

Slovo reads and writes the WhisperKit (Whisper) model only under
`~/Library/Application Support/slovo/models`, in app-owned storage, and never in
the user's Documents folder. `WhisperKitEngine` pins the download base there, and
fails the load rather than use another folder when Application Support cannot be
created.

The `.gitignore` rules make these categories uncommittable, whether or not a
matching file exists on disk today:

- `data/*.db*` — any local database and its sidecars
- `data/seed*.sql` — any seed variant
- `.env*` — dotenv files
- `secrets/`, `*.key`, `*.pem`, `*.p12`, `*.p8` — key and certificate material
- `*.token`, `credentials*.json`, `id_rsa*` — tokens, credential JSON, SSH keys

The checked-in schema is safe; user data and seed content are not.

## Speech Model

Slovo loads the speech model through WhisperKit at launch. Each attempt loads it
from the app cache first. An attempt whose local load succeeds sends nothing to
Hugging Face, except that a tokenizer file missing from the cache, or one that
cannot be loaded, is requested from Hugging Face inside that load, which then
succeeds. WhisperKit's download path runs only when the local load fails: the
first run, or a cached copy missing a file the load needs. It downloads the
files that are missing or whose upstream version changed; a file damaged in
place is kept while the commit or etag stored for it at download still matches
the server's. A newer model published upstream is not fetched while the cached
copy loads. Slovo retries a failed attempt on its own, after 1
second, then after pauses that double up to 60 seconds, until the model loads.
An attempt that falls back to the download path makes the requests described
next; offline, its first file-list request fails and nothing is sent. The
download path asks Hugging Face (`huggingface.co`) for the model repository's
file list twice, then for the metadata of each model file, before it downloads
what is missing or changed. The first run downloads the model files and a
tokenizer. A local load reads the cached tokenizer from disk. The requests name
the model's repository and files and carry no dictated content.

No request to Hugging Face carries your own Hugging Face token. The library would
send one it finds in the environment variables `HF_TOKEN` or
`HUGGING_FACE_HUB_TOKEN`, so Slovo removes both from its own process at launch,
before it loads the model. The download needs no token: Hugging Face's API, asked
without one, reports the repositories `argmaxinc/whisperkit-coreml` at `0f63a780`
and `openai/whisper-large-v3`, the tokenizer's, at `06f233fe` as neither private
nor gated.

Source: `argmax-oss-swift` 1.2.0 at commit `a2e6e622`, read, not run. The local
load's setup, with no request when a model folder is given:
[`WhisperKit.setupModels`](https://github.com/argmaxinc/argmax-oss-swift/blob/a2e6e622cb6d26dda8df9f3182bd72575432e655/Sources/WhisperKit/Core/WhisperKit.swift#L322-L325).
The first file list and the call to `snapshot`:
[`WhisperKit.download`](https://github.com/argmaxinc/argmax-oss-swift/blob/a2e6e622cb6d26dda8df9f3182bd72575432e655/Sources/WhisperKit/Core/WhisperKit.swift#L262-L303).
The second file list:
[`HubApi.snapshot`](https://github.com/argmaxinc/argmax-oss-swift/blob/a2e6e622cb6d26dda8df9f3182bd72575432e655/Sources/ArgmaxCore/External/Hub/HubApi.swift#L640).
The metadata request for each file, and the return without a download when the
file is unchanged:
[`HubFileDownloader.download`](https://github.com/argmaxinc/argmax-oss-swift/blob/a2e6e622cb6d26dda8df9f3182bd72575432e655/Sources/ArgmaxCore/External/Hub/HubApi.swift#L486-L515).
The token lookup, which reads those two variables and no file:
[`HubApi.hfTokenFromEnv`](https://github.com/argmaxinc/argmax-oss-swift/blob/a2e6e622cb6d26dda8df9f3182bd72575432e655/Sources/ArgmaxCore/External/Hub/HubApi.swift#L131-L142).
The header that carries a token when there is one:
[`HubApi.httpGet`](https://github.com/argmaxinc/argmax-oss-swift/blob/a2e6e622cb6d26dda8df9f3182bd72575432e655/Sources/ArgmaxCore/External/Hub/HubApi.swift#L170-L174).
The tokenizer, read from disk when cached and requested again when the file is missing or its load fails:
[`ModelUtilities.loadTokenizer`](https://github.com/argmaxinc/argmax-oss-swift/blob/a2e6e622cb6d26dda8df9f3182bd72575432e655/Sources/WhisperKit/Utilities/ModelUtilities.swift#L17-L77).

## Permissions

First-run setup tracks only the blockers proven by the current runtime:
Microphone and keyboard control (the Accessibility permission). Input
Monitoring is requested only as a targeted hotkey recovery path if the global
event tap cannot start.

## Logging

Logs must not contain:

- transcript text
- cleanup answer
- prompts
- API keys
- API response bodies
- database row payloads
- raw Accessibility context

Runtime logging is limited to coarse status, counts, lengths, and failure classes.
In the clear it carries elapsed times in milliseconds, the model-load state token,
the model-load source token (`cache` or `download`), and the Error cue's reason
token. It also carries five numbers about each dictation: the transcript's
length in characters, how many captured audio chunks recognition accepted and
how many it refused, the captured audio's sample count, and how far into the
recording, in seconds, recognition had confirmed text at key-up. The key-up
decode adds one fixed token: its plan, one of three names. Five cue lines carry the
cue's name (one of three), and two of them also its elapsed milliseconds. They
carry dictation timing and no user text. A cleanup failure adds its kind and, for a
provider failure, the provider's HTTP status. A checked cleanup adds one line: how many
attempts ran, which one was inserted, its risk, one fixed word for why the attempts ended,
the elapsed milliseconds, the lengths of the transcript and of the inserted text in
characters, and the version of Jev that answered. A check without a result adds its HTTP
status, when there was a reply, and its milliseconds. A failed pronunciation request adds its HTTP
status, when there was a reply. A failed mute of system output adds the name of its
failing step (one of six) and the CoreAudio status number. A failed restore adds
that status number alone. A failed microphone start adds the name of its failing
step (one of two) and, where one exists, the CoreAudio status number or the
engine's error code. None of these names a device. A launch that finds stored
settings damaged or in conflict logs how many it found, never their names or
values; stored settings that are not a JSON object log one fixed line saying the
defaults were used. A disable of the key tap by macOS logs one of two fixed lines,
for a timeout or for user input, with a true or false flag saying whether an open
key hold was released. Enabling the tap again and removing it log one fixed line each.
A failed updater start or an aborted update check logs one
fixed line with the updater's integer error code; a check that found no update
logs nothing. Error text is logged privately; transcripts, cleanup answers
and keys never reach the log.

## Clipboard

Text insertion uses clipboard paste because it is reliable for mixed Cyrillic and
Latin text. The injector checks secure input before touching the pasteboard and
fails closed for secure fields. The previous clipboard contents are put back
once the focused field's caret sits right after the inserted text, or 3 seconds
after the text was sent when Slovo cannot see that. Until then the clipboard
holds the dictated text. Through the Accessibility permission Slovo reads only
which element has focus, where its caret is and, when that first read gets no caret, the
application's role, never the text in it, and sets nothing in the other app. After the role read, a Chromium or Electron app switches its own basic accessibility mode on (a run of Chrome 159.0.8154.110 on macOS 27.0). The
contents are not put back if the clipboard changed in the meantime, so a copy
made during that wait is kept. The dictation itself ends when the paste is sent,
so the clipboard can come back after it; quitting Slovo, or its update restart,
puts it back first. Until then Slovo holds the previous contents in its memory,
and drops them once the restore runs or is skipped.

## Cloud Cleanup

Cleanup is text-only and runs through OpenRouter while cleanup is on (the
default): **Clean Up Dictation** in the menu bar and in Settings → Cleanup.
What each cleanup request carries is the cleanup-request row
of Data Paths. The cleanup, check and pronunciation requests also name the app in two headers, `X-Title: Slovo`
and `HTTP-Referer: https://github.com/Akurganow/slovo`. The setting is read once
per dictation, when its recording begins. In raw mode at that moment, whether from the Clean Up Dictation toggle off
or from no OpenRouter key stored, the
cleanup path is never taken: no cleanup request is made, nothing is sent to
OpenRouter, and the raw transcript is pasted once at key-up. A setting
changed during the hold applies from the next dictation, so a dictation that
began with cleanup on sends its transcript even if the setting is switched off
before key-up.

For Anthropic models the provider holds a cached form of the instructions, which
carry no vocabulary and nothing dictated, in memory, not at rest, for at least an hour after the last dictation
that read it, and deletes it promptly, though not immediately, once that hour
has passed (Anthropic documentation, "Prompt caching", "Data retention"; no
published revision). For OpenAI models the cached entry can cover the whole
request, the vocabulary, the advisory and the transcript included: OpenAI adds its
own breakpoint at the end of the user message, and the marker does not turn it
off. OpenAI keeps the entry as key-value tensors, not as text, shared with no
other organization, at least 30 minutes after the last read on GPT-5.6 and later,
and possibly longer (OpenAI documentation, "Prompt caching", "What is the prompt
cache?", "How caching works", "Cache location" and "Cache lifetime"; no published
revision).

For DeepSeek models, the DeepSeek API caches by default, on disk. Each request
builds cache prefix units that end at the end of the user input and at the end of
the model output, so the cached prefix can hold the vocabulary, the advisory and
the transcript. An unused cache is cleared "usually within a few hours to a few
days" (DeepSeek documentation, "Context Caching", "Cache Persistence and Hit
Rules" and "Additional Notes", https://api-docs.deepseek.com/guides/kv_cache; no
published revision). For Qwen models, Alibaba Cloud Model Studio keeps an implicit
cache of a common prefix of at least 1,024 tokens, and the cache cannot be
disabled. The documentation names no fixed validity period, says the system
periodically clears data unused for a long time, and says cache data is isolated
per account (Alibaba Cloud documentation, "Qwen Context Cache feature",
"Implicit cache" and "FAQ", https://www.alibabacloud.com/help/en/model-studio/context-cache;
revision "Last Updated: Dec 04, 2026"). For MiMo models, no caching documentation
from Xiaomi could be read, so what is held, where and for how long is unknown.

These descriptions cover each vendor's own service. OpenRouter serves these models
through several third-party providers: for DeepSeek V4.1 Flash, DeepSeek's own API
is not among them, and for Qwen 3.8 Flash they are Alibaba Cloud Int. and
Featherless. OpenRouter may route a dictation to any provider listed for the
model, and each provider caches under its own terms, which this page does not
describe (OpenRouter provider pages: https://openrouter.ai/deepseek/deepseek-v4.1-flash/providers,
https://openrouter.ai/qwen/qwen3.8-flash/providers and
https://openrouter.ai/xiaomi/mimo-v2.6-flash/providers; no published revision).

After each cleanup answer Slovo sends the cleanup check request. It asks Jev, a decision model of
TypeSafe, whether the answer lost, added, wrongly kept or wrongly translated something. After
a doubtful answer Slovo cleans the transcript again, so one dictation makes at most three cleanup
requests and three check requests, all within one time limit. A check that gives no result
is not repeated, and the answer is inserted unchecked.

TypeSafe's terms with a customer let it hold Input while the agreement runs and name no
shorter period for one request (TypeSafe, "Data Processing Addendum", Schedule I, sections 6
and 8, https://typesafe.ai/legal/data-processing; revision "Last updated Dec 17, 2026"). They do
not mention OpenRouter. OpenRouter says that TypeSafe's endpoints do not train on requests sent
with OpenRouter's credentials, and that some of them support zero data retention while others may
keep prompts (OpenRouter provider page, "What is TypeSafe's data policy on OpenRouter?",
https://openrouter.ai/provider/typesafe; no published revision). Slovo asks for neither kind, so
which one serves a check is unknown. Jev "is not trained on customer requests or responses"
(TypeSafe documentation, "Models", "Data handling", https://docs.typesafe.ai/models.md; no
published revision).

OpenRouter stores no prompt and no response of a request, cleanup, check or pronunciation, except in the cases its
page lists: you opted in to its logging or to its use of them, the content is flagged as
potential child sexual abuse material, or the endpoint is one marked for Safety Retention. It
puts a small sample of prompts into categories and stores the category anonymously. It stores
metadata of each request, such as token counts and latency, without the content (OpenRouter
documentation, "Data Collection", https://openrouter.ai/docs/guides/privacy/data-collection.md;
no published revision). The page speaks of requests in general and does not name the check's
endpoint, `/api/v1/decisions`.

A dictation set to translate by the translate key is translated in the cleanup request
itself. Raw audio still never leaves.

If OpenRouter is unavailable, rate-limited, misconfigured, or returns an
unusable response for the first cleanup request of a dictation, or that request
fails in any other way, Slovo falls back to the direct, untranslated transcript and
shows a transient failure glyph instead of dropping the dictation. If a repeat
fails, Slovo inserts the best answer so far and shows no glyph.

Slovo asks the cleanup model how each vocabulary term is said, so that it can find the term under
another spelling in a transcript. The pronunciation request holds fixed instructions and the one
term, nothing you dictated. It is sent only while cleanup is on and once the hotkey is ready, for
the terms already stored and for each new one. A term is asked about until its pronunciation is
stored; an answer that holds none is stored as empty. After a failed request Slovo pauses, from one
second to an hour. A new or removed term, another cleanup model or a replaced key ends the pause.

Slovo also sends OpenRouter the key-scope request, so the model pickers offer
only the models your key can call. On each of these occasions it is sent only
while cleanup is on and once the hotkey is ready:

- once the hotkey is ready after launch, and again after each setup retry (a
  permission granted, or **Retry Setup**) while the list is still unknown;
- when cleanup turns on: the switch turned back on, or a first key saved;
- when a new key replaces the saved one;
- after the first cleanup request of a dictation, when OpenRouter answers it with
  HTTP status 404.

When a new key is saved, or the Clean Up Dictation toggle is switched off and on, while a request is
still running, Slovo discards that request's answer and sends a new one. After a
404, no new request starts while one is running. A failed request is not
retried; the next occasion tries again.

## Automatic Updates

Updates download silently in the background. The feed request names the app and
its version in its `User-Agent` header and sends no system profile; nothing
about your dictation is sent.

Source: Sparkle 2.10.0 at commit `eef1a539`, read, not run. The `User-Agent`:
[`SPUUserAgent+Private.m`](https://github.com/sparkle-project/Sparkle/blob/eef1a539a373c1f1a320624b1130fc5de7b2e100/Sparkle/SPUUserAgent+Private.m#L18-L22).
A system profile is sent only while `SUSendProfileInfo` is true, and an unset key
reads as NO:
[`SPUUpdaterSettings.m`](https://github.com/sparkle-project/Sparkle/blob/eef1a539a373c1f1a320624b1130fc5de7b2e100/Sparkle/SPUUpdaterSettings.m#L349-L352),
[`SUHost.m`](https://github.com/sparkle-project/Sparkle/blob/eef1a539a373c1f1a320624b1130fc5de7b2e100/Sparkle/SUHost.m#L400-L409).
`Resources/Info.plist` sets neither `SUSendProfileInfo` nor
`SUEnableSystemProfiling`, the key that lets the permission prompt offer the
profile; the Sparkle documentation gives it the default NO
([Customization](https://github.com/sparkle-project/sparkle-project.github.io/blob/6524f21db542632ad754264cd4d529195f8f4c55/documentation/customization/index.md#L29),
read at `6524f21`).
