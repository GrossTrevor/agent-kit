# duration: requirements

R1. WHEN the duration is an hour or more THE function `format_duration <seconds>` SHALL print hours, minutes and seconds,
as in `1h 1m 40s` for 3700. Hours aren't turned into days: 90061 is `25h 1m 1s`.

R2. WHEN the duration is under an hour THE function SHALL print what it prints today.

R3. IF the argument is missing, empty or anything but the digits 0 to 9 THEN THE function SHALL print nothing on stdout and
return 2.

A part that is zero is still printed: 3600 is `1h 0m 0s`. Leading zeros don't occur.
