# Invoice totals: requirements

Amounts are whole cents.

R1. THE function `line_total <units> <unit cents>` SHALL print the line's amount.

R2. THE function `vat <cents>` SHALL print 21% of the amount, in whole cents.

R3. THE function `invoice_total` SHALL read line amounts on stdin and print their sum with VAT.
