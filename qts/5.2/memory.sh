# In the VM: what is in memory, to compare two systems.  Names and numbers only.
sync
echo 3 > /proc/sys/vm/drop_caches
grep -E '^(MemTotal|MemFree|Buffers|Cached|Shmem|AnonPages|Mapped|Slab|KernelStack|PageTables|SwapTotal|SwapFree):' /proc/meminfo
df -k / /tmp /mnt/ext | awk 'NR > 1 { print $6, "used", $3, "KB" }'
echo "== programs, resident memory of their own in KB"
# one awk for all, a program has some hundred lines
cat /proc/[0-9]*/smaps 2> /dev/null | awk '
	/^[0-9a-f]+-/ {
		if ($0 ~ /\[stack\]/) stack = 1
		else if (stack) { done(); stack = 0 }
		if ($0 ~ /ld-musl/) libc = "musl"
		# ARM has [sigpage] and [vectors] behind the stack
		if (name == "" && $6 ~ /^\//) { name = $6; sub(/.*\//, "", name) }
	}
	/^(Private_Dirty|Private_Clean|Swap):/ { kb += $2 }
	function done() {
		k = name " " libc; n[k]++; s[k] += kb; t += kb; all++
		name = ""; libc = "glibc"; kb = 0
	}
	BEGIN { libc = "glibc" }
	END {
		done()
		for (k in n) print s[k], n[k], k
		print t, all, "all"
	}' | sort -rn | head -n 40
