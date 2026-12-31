"""Drives a real interactive zsh in a terminal and checks how it behaves.
Usage: interactive.py <throwaway HOME, set up by test.sh>"""
import fcntl, os, pty, re, select, struct, subprocess, sys, termios, time

HOME = os.path.realpath(sys.argv[1])
TIMEOUT = 20
failed = False


def report(desc, ok, detail=""):
    global failed
    print(f"  ok    {desc}" if ok else f"  FAIL  {desc}: {detail}", flush=True)
    failed = failed or not ok


def plain(s):
    s = re.sub(r"\x1b\][^\x07\x1b]*(\x07|\x1b\\)", "", s)
    return re.sub(r"\x1b\[[0-9;?]*[a-zA-Z]|\x1b[=>]", "", s)


def path(name):
    return os.path.join(HOME, name)


def read(name):
    """Contents of a file in HOME; empty if a failed command never wrote it."""
    if not os.path.exists(path(name)):
        return ""
    with open(path(name), errors="replace") as f:
        return f.read()


env = {k: v for k, v in os.environ.items()
       if k not in ("SSH_CONNECTION", "ZDOTDIR", "PROMPT_HOST", "LS_COLORS", "LSCOLORS", "LESS")}
# An inherited EDITOR containing "vi" is what makes zsh pick vi keys
env.update(HOME=HOME, TERM="xterm-256color", EDITOR="nvim")

os.makedirs(path(".ssh"), mode=0o700)
with open(path(".ssh/config"), "w") as f:
    f.write("Host testhost9\n  HostName example.invalid\n")
os.makedirs(path("work/adir"))
os.makedirs(path("other"))
open(path("work/afile"), "w").close()

pid, fd = pty.fork()
if pid == 0:
    os.chdir(HOME)
    os.execvpe("zsh", ["zsh", "-i"], env)
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 120, 0, 0))


def chunk():
    """Read what's available; empty once the shell has exited."""
    try:
        return os.read(fd, 65536).decode(errors="replace")
    except OSError:   # Linux raises here, macOS returns nothing
        return ""


def until(done, timeout=TIMEOUT):
    """Read output until done(output) is true; returns the raw output."""
    out, end = "", time.time() + timeout
    while time.time() < end and not done(out):
        if select.select([fd], [], [], 0.1)[0]:
            new = chunk()
            if not new:
                break
            out += new
    return out


def settle(quiet=0.4):
    """Read until the shell has been quiet for a moment."""
    out = ""
    while select.select([fd], [], [], quiet)[0]:
        new = chunk()
        if not new:
            break
        out += new
    return out


count = 0


def run(cmd, timeout=TIMEOUT):
    """Run a command and wait for it to finish."""
    global count
    count += 1
    marker = f"done{count}"
    # Leading space: keeps the marker line out of the shell's history
    os.write(fd, f"{cmd}\r".encode())
    settle()
    os.write(fd, f" : > ~/{marker}\r".encode())
    until(lambda _: os.path.exists(path(marker)), timeout)
    settle()


def tab(text, want):
    """Type text, press Tab, wait for a match, then clear the line."""
    os.write(fd, text.encode())
    settle()
    os.write(fd, b"\t")
    out = until(lambda o: re.search(want, o) or re.search(want, plain(o)))
    os.write(fd, b"\x03")
    settle()
    return out


out = until(lambda o: "➜" in o, 60) + settle()
# zsh itself prints a "%" filler before each prompt; anything else is an error
before = re.sub(r"^%\s*", "", plain(out).split("➜")[0].strip())
report("starts without errors", "➜" in out and not before, repr(before[-300:]))

run(" { print $HISTSIZE $SAVEHIST; bindkey -lL main; print -r -- $LESS; alias keep;"
    " for c in ssh autossh tunnel sbt node; do print $c=${_comps[$c]:-NONE}; done;"
    " unique=(${(u)path}); print dups=$(( $#path - $#unique )) } > ~/state")
state = read("state")
report("large history", state.startswith("120000 100000"), state[:60])
report("emacs keys despite EDITOR=nvim", "bindkey -A emacs main" in state, state[:120])
report("pager uses a separate screen", re.search(r"^-F?R$", state, re.M) and "keep=" in state, state)
report("completions registered", "=NONE" not in state, state)
report("no duplicate PATH entries", "dups=0" in state, state)

run("echo alpha one")
run("echo dup")
run("echo dup")
run(" echo secretword")
run("print beta")
history = read(".zsh_history")
report("history drops duplicates", history.count("echo dup") == 1, history)
report("leading space skips history", "secretword" not in history, history)

os.write(fd, b"echo al")
settle()
os.write(fd, b"\x1b[A")
settle()
run(" > ~/up")
report("Up searches by prefix", read("up").strip() == "alpha one", repr(read("up")))

run("cd ~/work")
run("cd ~/other")
run("cd -1 && pwd > ~/cwd")
report("cd -1 goes back", read("cwd").strip() == path("work"), read("cwd"))

for cmd in ("autossh", "tunnel"):
    out = tab(f"{cmd} testh", "ost9")
    report(f"{cmd} completes hosts", "ost9" in plain(out), repr(plain(out)[-80:]))

out = tab("ls a", r"\x1b\[0?1;34m[^\n]*adir")
report("completion menu colors directories", re.search(r"\x1b\[0?1;34m[^\n]*adir", out), repr(out[-200:]))

os.write(fd, b"sleep 5\r")
out = plain(until(lambda o: re.search(r"➜ .*\d+s ", plain(o)), 15))
report("prompt shows slow commands' duration", re.search(r"➜ work [56]s ", out), repr(out[-80:]))

os.write(fd, b" exit\r")
settle()
os.close(fd)
os.waitpid(pid, 0)


def prompt(**extra):
    r = subprocess.run(["zsh", "-ic", 'print -r -- "P:$(print -P -- "$PROMPT")"'], cwd=HOME,
                       env={**env, **extra}, stdin=subprocess.DEVNULL, capture_output=True, text=True)
    return plain(r.stdout).split("P:")[-1].strip()


local = prompt()
report("no hostname locally", local == "➜ ~", repr(local))
remote = prompt(SSH_CONNECTION="x")
report("hostname over SSH", re.fullmatch(r"➜ \S+ ~", remote), repr(remote))
with open(path(".zshrc.local"), "w") as f:
    f.write("PROMPT_HOST=mybox\n")
named = prompt(SSH_CONNECTION="x")
report("custom name over SSH", named == "➜ mybox ~", repr(named))

sys.exit(failed)
