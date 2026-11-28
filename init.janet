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
(register-modeline-cb
 (fn [_] (string "Hello from modeline")))

(register-modeline-cb
 clock-cb
 @{
	 :priority 500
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
