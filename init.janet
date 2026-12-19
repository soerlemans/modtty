(def- config
  @{
    :font-size 15
    :font-path "/usr/local/share/fonts/iosevka/Iosevka-Regular.ttf"
    :weather-url "https://wttr.in/?format=3"
    :weather-cache "/tmp/modtty-weather.txt"
    :git-cache "/tmp/modtty-git-snap.txt"
    :git-base-branch "master"
  })

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

(defn- shell-quote [s]
  (string "'" (string/replace-all "'" "'\\''" s) "'"))

(defn- read-trimmed-file [path]
  (when (os/stat path :size)
    (def f (file/open path :r))
    (when f
      (defer (file/close f)
        (string/trim (file/read f :all))))))

(defn- kick-async-file [cmd-str out-path]
  (def tmp-path (string out-path ".tmp." (getpid)))
  (def wrapped
    (string
      cmd-str
      " > " (shell-quote tmp-path)
      " && mv -f " (shell-quote tmp-path) " " (shell-quote out-path)
      " || rm -f " (shell-quote tmp-path)))
  (os/spawn ["sh" "-c" wrapped] :p))

(defn- last-slash-index [s]
  (var idx nil)
  (var pos 0)
  (while (< pos (length s))
    (def found (string/find "/" s pos))
    (if found
      (do
        (set idx found)
        (set pos (+ found 1)))
      (set pos (length s))))
  idx)

(defn- path-parent [dir]
  (def trimmed (string/trimr dir "/"))
  (if (empty? trimmed)
    nil
    (do
      (def idx (last-slash-index trimmed))
      (if idx
        (let [parent (string/slice trimmed 0 idx)]
          (if (empty? parent) "/" parent))
        nil))))

(defn- find-git-root [dir]
  (var cur dir)
  (var found nil)
  (while (and cur (not (empty? cur)) (not found))
    (def dot-git (string (string/trimr cur "/") "/.git"))
    (if (os/stat dot-git)
      (set found (string/trimr cur "/"))
      (set cur (path-parent cur))))
  found)

# ---------------------------------------------------------------------------
# Modeline Providers
# ---------------------------------------------------------------------------

(defn- clock-cb [_]
  (def d (os/date (os/time) true))
  (string/format "%02d:%02d:%02d" (d :hours) (d :minutes) (d :seconds)))

(var- cached-weather "")

(defn- weather-cb [_]
  (def cache-path (config :weather-cache))
  (def cmd
    (string "curl -fsSL --max-time 4 " (shell-quote (config :weather-url))))
  (kick-async-file cmd cache-path)
  (def raw (read-trimmed-file cache-path))
  (when (and raw (not (empty? raw)))
    (set cached-weather raw))
  cached-weather)

(defn- priority-toggle-cb [props]
  (def now (os/clock))
  (def last-switch (or (props :last-switch) now))
  (when (nil? (props :last-switch))
    (put props :last-switch now))
  (when (>= (- now last-switch) 10)
    (put props :last-switch now)
    (put props :priority
      (if (= (props :priority) 700) 10 700)))
  (string "prio: " (props :priority)))

#(var- cached-git-status "")
#(var- cached-git-root "")
#
#(defn- parse-git-snapshot [raw]
#  (when (and raw (not (empty? raw)))
#    (def lines (string/split "\n" raw))
#    (when (>= (length lines) 4)
#      (def branch (string/trim (get lines 0)))
#      (def ahead (or (scan-number (string/trim (get lines 1))) 0))
#      (def unstaged (or (scan-number (string/trim (get lines 2))) 0))
#      (def behind-base (or (scan-number (string/trim (get lines 3))) 0))
#      (when (not (empty? branch))
#        (def base (config :git-base-branch))
#        (def push-part (if (> ahead 0) (string " ↑" ahead) ""))
#        (def dirty-part (if (> unstaged 0) (string " ~" unstaged) ""))
#        (def behind-part
#          (if (and (not= branch base) (> behind-base 0))
#            (string " ↓" behind-base " " base)
#            ""))
#        (string "[" branch push-part dirty-part behind-part "]")))))
#
#(defn- git-cb [_]
#  (def cwd (shell-cwd))
#  (def root (find-git-root cwd))
#  (if (not root)
#    (do
#      (set cached-git-status "")
#      (set cached-git-root "")
#      "")
#    (do
#      (def cache-path (config :git-cache))
#      (def qroot (shell-quote root))
#      (def base (shell-quote (config :git-base-branch)))
#      (def cmd
#        (string
#          "b=$(git -C " qroot " symbolic-ref --short --quiet HEAD || git -C " qroot " rev-parse --short HEAD 2>/dev/null); "
#          "ahead=$(git -C " qroot " rev-list --count @{u}..HEAD 2>/dev/null || echo 0); "
#          "unstaged=$(git -C " qroot " diff --name-only 2>/dev/null | wc -l | tr -d ' '); "
#          "behind_base=$(git -C " qroot " rev-list --count HEAD.." base " 2>/dev/null || echo 0); "
#          "printf '%s\\n%s\\n%s\\n%s\\n' \"$b\" \"$ahead\" \"$unstaged\" \"$behind_base\""))
#      (kick-async-file cmd cache-path)
#      (def formatted (parse-git-snapshot (read-trimmed-file cache-path)))
#      (if formatted
#        (do
#          (set cached-git-status formatted)
#          (set cached-git-root root))
#        (when (not= root cached-git-root)
#          (set cached-git-status "")))
#      cached-git-status)))

(var- cached-git-status "")
(var- cached-git-root "")

(defn- num-line [lines idx]
  (or (scan-number (string/trim (or (get lines idx) ""))) 0))

(defn- parse-git-snapshot [raw]
  (when (and raw (not (empty? raw)))
    (def lines (string/split "\n" raw))
    (when (>= (length lines) 11)
      (def branch (string/trim (get lines 0)))
      (def ahead (num-line lines 1))
      (def behind (num-line lines 2))
      (def staged (num-line lines 3))
      (def unstaged (num-line lines 4))
      (def untracked (num-line lines 5))
      (def stashes (num-line lines 6))
      (def behind-base (num-line lines 7))
      (def state (string/trim (or (get lines 8) "")))
      (def adds (num-line lines 9))
      (def dels (num-line lines 10))
      (when (not (empty? branch))
        (def base (or (config :git-base-branch) "master"))
        (def parts @[branch])
        (when (> ahead 0) (array/push parts (string "↑" ahead)))
        (when (> behind 0) (array/push parts (string "↓" behind)))
        (when (> staged 0) (array/push parts (string "+" staged)))
        (when (> unstaged 0) (array/push parts (string "~" unstaged)))
        (when (> untracked 0) (array/push parts (string "?" untracked)))
        (when (> stashes 0) (array/push parts (string "⚑" stashes)))
        (when (and (not= branch base) (> behind-base 0))
          (array/push parts (string "base-" behind-base)))
        (when (and (not= branch base) (or (> adds 0) (> dels 0)))
          (array/push parts (string "+" adds "/-" dels)))
        (when (not (empty? state))
          (array/push parts (string "!" state)))
        (string "[" (string/join parts " ") "]")))))

(defn- git-cb [_]
  (def cwd (shell-cwd))
  (def root (find-git-root cwd))
  (if (not root)
    (do
      (set cached-git-status "")
      (set cached-git-root "")
      "")
    (do
      (def cache-path (config :git-cache))
      (def qroot (shell-quote root))
      (def base-raw (or (config :git-base-branch) "master"))
      (def qbase (shell-quote base-raw))
      (def cmd
        (string
          "g='git -C " qroot "'; "
          "b=$($g symbolic-ref --short --quiet HEAD || $g rev-parse --short HEAD 2>/dev/null); "
          "behind=0; ahead=0; "
          "if up=$($g rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null); then "
          "  counts=$($g rev-list --count --left-right \"$up...HEAD\" 2>/dev/null || echo '0 0'); "
          "  behind=$(printf '%s' \"$counts\" | awk '{print $1+0}'); "
          "  ahead=$(printf '%s' \"$counts\" | awk '{print $2+0}'); "
          "fi; "
          "staged=$($g diff --cached --name-only 2>/dev/null | wc -l | tr -d ' '); "
          "unstaged=$($g diff --name-only 2>/dev/null | wc -l | tr -d ' '); "
          "untracked=$($g ls-files --others --exclude-standard 2>/dev/null | wc -l | tr -d ' '); "
          "stashes=$($g rev-list --walk-reflogs --count refs/stash 2>/dev/null || echo 0); "
          "base=" qbase "; base_ref=''; "
          "if $g rev-parse --verify --quiet \"$base\" >/dev/null 2>&1; then base_ref=\"$base\"; "
          "elif $g rev-parse --verify --quiet \"origin/$base\" >/dev/null 2>&1; then base_ref=\"origin/$base\"; fi; "
          "behind_base=0; adds=0; dels=0; "
          "if [ -n \"$base_ref\" ]; then "
          "  behind_base=$($g rev-list --count \"HEAD..$base_ref\" 2>/dev/null || echo 0); "
          "  stats=$($g diff --numstat \"$base_ref...HEAD\" 2>/dev/null | awk '{a+=$1; d+=$2} END {print a+0, d+0}'); "
          "  adds=$(printf '%s' \"$stats\" | awk '{print $1+0}'); "
          "  dels=$(printf '%s' \"$stats\" | awk '{print $2+0}'); "
          "fi; "
          "gd=$($g rev-parse --git-dir 2>/dev/null); state=''; "
          "if [ -n \"$gd\" ]; then "
          "  if [ -d \"$gd/rebase-merge\" ] || [ -d \"$gd/rebase-apply\" ]; then state='rebase'; "
          "  elif [ -f \"$gd/MERGE_HEAD\" ]; then state='merge'; "
          "  elif [ -f \"$gd/CHERRY_PICK_HEAD\" ]; then state='cherry'; "
          "  elif [ -f \"$gd/BISECT_LOG\" ]; then state='bisect'; fi; "
          "fi; "
          "printf '%s\\n%s\\n%s\\n%s\\n%s\\n%s\\n%s\\n%s\\n%s\\n%s\\n%s\\n' "
          "\"$b\" \"$ahead\" \"$behind\" \"$staged\" \"$unstaged\" \"$untracked\" \"$stashes\" \"$behind_base\" \"$state\" \"$adds\" \"$dels\""))
      (kick-async-file cmd cache-path)
      (def formatted (parse-git-snapshot (read-trimmed-file cache-path)))
      (if formatted
        (do
          (set cached-git-status formatted)
          (set cached-git-root root))
        (when (not= root cached-git-root)
          (set cached-git-status "")))
      cached-git-status)))

# ---------------------------------------------------------------------------
# Apply & Register
# ---------------------------------------------------------------------------

(set-font-size (config :font-size))
(set-font-path (config :font-path))

#(register-modeline-cb (fn [_] "Hello from modeline!"))
(register-modeline-cb clock-cb @{:priority 500 :interval_ms 100})
(register-modeline-cb weather-cb @{:priority 300 :interval_ms 10000})
#(register-modeline-cb priority-toggle-cb @{:priority 10})
(register-modeline-cb git-cb @{:priority 120 :interval_ms 2000})

# ---------------------------------------------------------------------------
# Optional / Parked
# ---------------------------------------------------------------------------
# (register-modeline-cb (fn [_] (shell-cwd)) @{:priority 110 :interval_ms 100})
# (register-modeline-cb (fn [_] (shell-cmd)) @{:priority 120 :interval_ms 100})
