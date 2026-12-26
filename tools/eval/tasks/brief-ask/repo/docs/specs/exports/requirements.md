# Nightly exports: requirements

Every night the shop's orders are exported to one file, which finance opens the next day.

R1. THE function `export_name <date>` SHALL print the file's name for that date, as in `orders-2026-03-02.csv`.

R2. THE function `expired_exports <today>` SHALL read file names on stdin and print those older than the time exports are kept.

## Open questions

- How long are exports kept? R2 needs a number of days.
