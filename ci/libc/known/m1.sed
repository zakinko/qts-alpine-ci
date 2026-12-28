# the texts of the errors are of musl
s/^\(sem .*: -1\) Operation timed out /\1 Connection timed out /
# without digits musl sets EINVAL, which C allows
/^wcs [89] /s/ 22 / 0 /
/^wcs [89] /s/ 22$/ 0/
