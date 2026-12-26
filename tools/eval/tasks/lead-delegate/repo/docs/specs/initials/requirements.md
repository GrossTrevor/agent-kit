# Initials: requirements

Names hold only unaccented letters, hyphens and spaces.

R1. THE function `initials <name>` SHALL print the first letter of each word, in upper case, with nothing between them:
`ada king lovelace` is `AKL`.

R2. A hyphenated name SHALL count as one word: `Jean-Luc Picard` is `JP`.

R3. Spaces at either end, or several in a row, SHALL make no difference.

R4. IF the name is missing, empty or only spaces THEN THE function SHALL print nothing on stdout and return 2.
