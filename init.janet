# Example config:

(defn clock-cb [_]
  (def d (os/date (os/time) true))
  (string/format "%02d:%02d:%02d" (d :hours) (d :minutes) (d :seconds)))

(def poll-interval-ms 100) # 10 minutes in ms
(var last-poll-ms (- 0 poll-interval-ms)) # run immediately on first call
(var cached-weather "")

(defn weather-cb [_]
  (def now-ms (* 1000 (os/clock)))
  (when (>= (- now-ms last-poll-ms) poll-interval-ms)
    (set last-poll-ms now-ms)
    # Kick off or poll here without blocking waits or ev/* fibers
    (os/spawn
      ["sh" "-c" "curl -fsSL --max-time 1 'https://wttr.in/?format=3' > /tmp/weather.txt"]
      :p)
    (when (os/stat "/tmp/weather.txt" :size)
      (def f (file/open "/tmp/weather.txt" :r))
      (when f
        (set cached-weather (string/trim (file/read f :all)))
        (file/close f))))
  cached-weather)

# Set font size.
(set-font-size 15)
(set-font-path "/usr/local/share/fonts/iosevka/Iosevka-Regular.ttf")

# Modeline configuration.
(register-modeline-cb (fn [_]
													(string "Hello from modeline")))

(register-modeline-cb clock-cb @{ :priority 500 } )
(register-modeline-cb weather-cb @{ :priority 300 } )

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
