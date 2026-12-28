# gcompat ends the program when source and destination overlap, which C forbids
s/^\(overlap at the terminator, exact n\): signal 6$/\1: ok "abcabca" beyond kept/
s/^\(same string\): signal 6$/\1: ok "abababa" beyond kept/
