# Example config:

(defn clock-cb [_]
  (def d (os/date (os/time) true))
  (string/format "%02d:%02d:%02d" (d :hours) (d :minutes) (d :seconds)))

(var cached-weather "")
(var local-weather "")
(defn weather-cb [_]
  # Kick off or poll here without blocking waits or ev/* fibers
  (os/spawn
    ["sh" "-c" "curl -fsSL --max-time 4 'https://wttr.in/?format=3' > /tmp/weather.txt"]
    :p)
  (when (os/stat "/tmp/weather.txt" :size)
    (def f (file/open "/tmp/weather.txt" :r))
    (when f
      (def local-weather (string/trim (file/read f :all)))
			# The curl command can fail so we want a fallback to use the cached value.
			(when (not (empty? local-weather))
				(set cached-weather local-weather))
      (file/close f)))
	cached-weather)

# Set font size.
(set-font-size 15)
(set-font-path "/usr/local/share/fonts/iosevka/Iosevka-Regular.ttf")

# Modeline configuration.
(register-modeline-cb (fn [_] (string "Hello from modeline!")))

(register-modeline-cb
 clock-cb
 @{
	 :priority 500
	 :interval_ms 100
	})

(register-modeline-cb
 weather-cb
 @{
	 :priority 300
	 :interval_ms 10000 # Only update weather every 10s.
	})

# Adjust priority every 10 seconds.
(register-modeline-cb
  (fn [props]
    (def now (os/clock))
    (def last-switch (or (props :last-switch) now))

    # Initialize :last-switch on first run
    (when (nil? (props :last-switch))
      (put props :last-switch now))

    # Toggle priority every 10 seconds
    (when (>= (- now last-switch) 10)
      (put props :last-switch now)
      (put props :priority
        (if (= (props :priority) 700) 10 700)))

    (string "prio: " (props :priority)))
  @{:priority 10})


# List current working directory.
#(register-modeline-cb
# (fn [props]
#	 (shell-cwd))
# @{
#	 :priority 110
#	 :interval_ms 100
#	})

# List last cmd.
#(register-modeline-cb
# (fn [props]
#	 (shell-cmd))
# @{
#	 :priority 120
#	 :interval_ms 100
#	})


# Show current branch if in git repo.
# And then show how many commits ahead of remote.
(var- cached-status "")
(var- cached-cwd "")

(defn- has-git-dir? [dir]
  (def stat (os/stat (string dir "/.git")))
  (and stat (= (get stat :mode) :directory)))

(defn- shell-quote [s]
  (string "'" (string/replace-all "'" "'\\''" s) "'"))

(defn- kick-git-snapshot [dir tmp-path]
  (def qdir (shell-quote dir))
  (def qtmp (shell-quote tmp-path))
  # Output format:
  # line 1: branch (or DETACHED)
  # line 2: ahead count (commits pushable to @{u}, 0 if no upstream)
  # line 3: unstaged tracked file count
  # line 4: commits in master not in HEAD
  (def cmd
    (string
      "git -C " qdir " rev-parse --is-inside-work-tree >/dev/null 2>&1 || { rm -f " qtmp "; exit 0; }; "
      "b=$(git -C " qdir " symbolic-ref --short --quiet HEAD || git -C " qdir " rev-parse --short HEAD 2>/dev/null); "
      "ahead=$(git -C " qdir " rev-list --count @{u}..HEAD 2>/dev/null || echo 0); "
      "unstaged=$(git -C " qdir " diff --name-only 2>/dev/null | wc -l | tr -d ' '); "
      "behind_master=$(git -C " qdir " rev-list --count HEAD..master 2>/dev/null || echo 0); "
      "printf '%s\\n%s\\n%s\\n%s\\n' \"$b\" \"$ahead\" \"$unstaged\" \"$behind_master\" > " qtmp))
  (os/spawn ["sh" "-c" cmd] :p))

(defn- parse-snapshot [raw]
  (when (and raw (not (empty? raw)))
    (def lines (string/split "\n" (string/trim raw)))
    (when (>= (length lines) 4)
      (def branch (string/trim (get lines 0)))
      (def ahead (or (scan-number (string/trim (get lines 1))) 0))
      (def unstaged (or (scan-number (string/trim (get lines 2))) 0))
      (def behind-master (or (scan-number (string/trim (get lines 3))) 0))
      (when (not (empty? branch))
        (def push-part
          (if (> ahead 0) (string " ↑" ahead) ""))
        (def dirty-part
          (if (> unstaged 0) (string " ~" unstaged) ""))
        (def behind-part
          (if (and (not= branch "master") (> behind-master 0))
            (string " ↓" behind-master " master")
            ""))
        (string "[" branch push-part dirty-part behind-part "]")))))

(defn- read-git-snapshot [dir tmp-path]
  (if (os/stat tmp-path :size)
    (do
      (def f (file/open tmp-path :r))
      (when f
        (def raw (file/read f :all))
        (file/close f)
        (def formatted (parse-snapshot raw))
        (when formatted
          (set cached-status formatted)
          (set cached-cwd dir))))
    (when (not= dir cached-cwd)
      (set cached-status ""))))

(defn- git-modeline [_props]
  (def cwd (shell-cwd))
  (if (and cwd (not (empty? cwd)) (has-git-dir? cwd))
    (do
      (def tmp-path "/tmp/modtty-git-snap.txt")
      (kick-git-snapshot cwd tmp-path)
      (read-git-snapshot cwd tmp-path)
      cached-status)
    (do
      (set cached-status "")
      (set cached-cwd "")
      "")))

(register-modeline-cb
  (fn [props]
    (or (git-modeline props) ""))
  @{
    :priority 120
    :interval_ms 1000
  })
