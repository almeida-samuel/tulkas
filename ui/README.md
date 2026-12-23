# Tulkas Web Interface

An optional local page that shows the cases of every repository you are working in, as they run, and starts and answers them. Claude Code runs on this computer; only the page runs in Docker.

## Use

It needs Docker with Compose, `jq`, and `rsync` (macOS includes `rsync`). Put the command on your `PATH` once, from this repository:

```bash
ln -s "$PWD/bin/tulkas" ~/.local/bin/tulkas
```

Then, from any folder:

```bash
tulkas web                      # every repository with a running Claude Code session
tulkas web ~/code/shop          # and this one, even without a session
tulkas web --port 8080
```

Open the address the terminal shows, with its key. The browser remembers the key, so after the first time `http://localhost:4747` is enough.

The terminal also shows the repositories, and the latest activity until you press Ctrl+C. Without `--port` it uses 4747, or the next free port. The first start builds the image, and so does the first start after `ui/` changes.

- **Which repositories.** Those of the sessions `claude agents --json` lists with a running process, checked every 3 seconds, plus the one you are in if it has cases. A repository stays listed until you stop the command, even if its session ends.
- **Menu.** On the left, every case: those waiting for you first, then the ones in progress, idle, and closed. On a phone the menu is the first page, and a floating bar of icons at the bottom leads to the Tulkas conversation (the praying hands), to the menu (the list), to a new case (the plus), and to how the framework works (the question mark).
- **Pray to Tulkas.** A conversation with Claude Code in the Tulkas repository (the one `tulkas` was installed from), to ask about the framework, a context, or your cases. It runs in the background like a case, and the page shows what you wrote and what Claude answered, without its tool calls. While Claude answers, write your next message and send it when it stops. "New conversation" starts over; the earlier one stays in Claude Code (`claude agents`). Only Claude Code for now: other tools can be added once they can run cases.
- **Agents.** A case shows its team as a tree, with what each agent is doing. Select one to see its mission and its latest tasks. The tree needs the case's context deployed (`scripts/deploy.sh`); restart the command after a deploy.
- **Context windows.** How full each agent's context window got, read from Claude Code's transcripts: the share of the window at its fullest, on each task, in the agent's card, and in the case's details, with the dispatcher's too. Anything over 60% is marked in gold, the case shows a warning naming it, and the case list says "context over 60%". The window comes from the model's name (`lib/context_use.rb`); set `TULKAS_CONTEXT_WINDOW=<tokens>` before `tulkas web` to use one size for every model. A model it doesn't know shows tokens only. It needs the session that runs the case, as for answers below, and a case continued in a new conversation shows that one's dispatcher.
- **Open in a terminal.** A case shows the command that opens its conversation in a terminal, with a button to copy it: `cd <folder> && claude --resume <id>`, or `claude attach <id>` for a background session, which can be resumed only once it is stopped. There is none when the conversation that opened the case isn't known, as with cases already closed when the command started.
- **Refresh.** Pages refresh on their own within a few seconds of a change.
- **Closed cases.** One whose worktree was removed appears only when its branch is checked out or merged. "Clear list", under Closed in the menu, takes the ones listed off the menu. Their files stay as they are, and the page of each repository still lists them. The names of the cleared cases are kept in `~/.cache/tulkas/cleared`: delete that file and start the command again to bring them back.

## Starting and Answering Cases

- **Start.** "New case" asks for the repository and what you need. It runs `/run-case` with your text in a background session. The contexts must be deployed (`scripts/deploy.sh`).
- **Answer.** A case that waits for you has a form with the options it offers, for each question when there are several, and room for your own words. The answer continues the conversation that opened the case, in the background, even if its terminal was closed long ago. To close a case, say so in the answer.
- **When the case is open in a terminal.** A case runs in one place at a time, so sending an answer from the page ends that terminal session and continues its conversation in the background. The page says so first. The terminal shows the command that resumes it there.
- **When Claude is working.** Write your answer, and send it when Claude stops.
- **When the conversation is gone.** Claude Code deletes old conversations. Sending an answer then starts a new one, which continues from the case files.
- **Permissions.** Sessions use your normal permission settings. When one needs an approval, the page shows the command that opens it: `claude attach <id>`.
- **They outlive the page.** Background sessions keep running after Ctrl+C. `claude agents` lists them, and `claude stop <id>` stops one.
- **New repositories.** Claude Code refuses to run in a folder you haven't trusted. Run `claude` there once first.

## From Another Device

The page accepts connections from this computer only. To open it on a phone, run a tunnel such as ngrok and allow its host name, one per line, in `~/.config/tulkas/hosts`:

```bash
mkdir -p ~/.config/tulkas && echo "example.ngrok.io" >> ~/.config/tulkas/hosts
tulkas web --port 4747
ngrok http 4747 --url https://example.ngrok.io
```

The terminal then also shows the tunnel's address with the key. Open that one on the phone, and only then add the page to the home screen. Whoever has the address and the key can run Claude Code on this computer, so share neither.

## How It Works

The container can't see the host's sessions or run Claude Code, and Docker can't add a folder to a running container. So `bin/tulkas` stays on the host and, every second:

1. copies the case folders (nothing else) of each repository to `~/.cache/tulkas/`. With the deployed role files, copied once at the start, this is all the container can read;
2. copies the Tulkas conversation's messages from its transcript in `~/.claude/projects/`, when it grew;
3. every 3 seconds, sums up how full the context of each case's dispatcher and agents got, from their transcripts, when they grew: only the model and token counts (each reply's input, read from cache or not), never what they say;
4. carries out the requests the page left as files: start a case, answer one, send a message in the Tulkas conversation, start a new conversation, or clear the closed cases from the menu.

The copy is deleted when the command stops. `lib/workspace.rb` describes its layout. The session that opened a case is the one whose transcript, in `~/.claude/projects/`, wrote the case's `request.md`. Claude Code doesn't promise that format; if it changes, answers start a new conversation instead of continuing the old one.

## Safety

The page can start Claude Code on this computer, so:

- It opens only with the key, kept in `~/.cache/tulkas/key`. Delete that file to get a new one.
- The port is published to this computer only, other host names are refused unless you allow them, and so are forms sent from other sites.
- The container sees only the copied case and role files, the conversation's messages, and the context-window counts, read-only. It can ask for nothing but the requests above: a case's in a repository listed on the page, the conversation's in the Tulkas repository, and clearing, which only keeps the names of cases. Your text reaches Claude as the request, the answer, or the message, never as a command-line option.
- Text from case files is always escaped.

## Code

| File | Does |
|---|---|
| `../bin/tulkas` | The command: finds the sessions, copies their cases, runs Claude Code, and runs the container |
| `compose.yaml` | The container: its image, port, folders, and limits. `tulkas web` runs it with Docker Compose and gives it its values, so `docker compose up` alone doesn't start the page |
| `server.rb` | Starts the web server and the terminal screen |
| `lib/workspace.rb` | The repositories, their sessions, and the Tulkas conversation |
| `lib/repository.rb` | Finds one repository's cases, in the checkout and in worktrees |
| `lib/case.rb` | Reads one case, in the current and the pre-1.0 format |
| `lib/team.rb` | Reads a context's role files: who reports to whom |
| `lib/agent_tree.rb` | The team as a tree, with what each agent is doing in a case |
| `lib/live_updates.rb` | Watches for changes and tells open pages to refresh |
| `lib/status_screen.rb` | The terminal screen |
| `lib/access.rb` | Lets in only browsers that have the key |
| `lib/host_requests.rb` | Asks the host to start or answer a case, to send a message in the Tulkas conversation, or to clear the closed cases |
| `lib/app.rb`, `lib/helpers.rb`, `views/`, `public/` | The pages |

`public/turbo.min.js` is [Turbo](https://turbo.hotwired.dev) 8.0.23 (MIT license), and `public/archivo.woff2` is the Latin part of [Archivo](https://github.com/Omnibus-Type/Archivo) (SIL Open Font License, `public/archivo-license.txt`), both copied as published.

Run the tests, from this repository:

```bash
docker build --tag tulkas-test ui && docker run --rm tulkas-test ruby test/web_test.rb
```
