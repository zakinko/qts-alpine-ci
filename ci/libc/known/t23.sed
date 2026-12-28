# without digits musl sets EINVAL, which C allows; glibc leaves errno alone
s/=0 end=0 errno=22$/=0 end=0 errno=7/
