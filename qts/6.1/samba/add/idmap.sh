# $1: item of [global], $2: value
_set_if_unset()
{
	[ -n "`/sbin/getcfg global "$1" -f ${CONFIG}`" ] || /sbin/setcfg global "$1" "$2" -f ${CONFIG}
}

# winbindd can only give a local group a SID when it has a range for new ids.
# Without it smbd does not find the group in "valid users" and the like, and
# "invalid users" lets its members in.  The range is the one setup_smb.sh takes
# when the NAS joins a domain; that writes its own items, leave them alone.
_init_idmap()
{
	local role="`/sbin/getcfg global "server role" -f ${CONFIG}`"
	[ "$role" != "active directory domain controller" ] || return 0
	[ "`/sbin/getcfg global "security" -u -f ${CONFIG}`" != "ADS" ] || return 0
	[ -z "`/sbin/getcfg global "idmap uid" -f ${CONFIG}`" ] || return 0
	[ -z "`/sbin/getcfg global "idmap config * : range" -f ${CONFIG}`" ] || return 0
	/sbin/setcfg global "idmap config * : backend" tdb -f ${CONFIG}
	/sbin/setcfg global "idmap config * : range" "`/sbin/getcfg Samba "System_Rid_Range" -d "400001-500000"`" -f ${CONFIG}
	# it remembers for a while that there was no SID
	/usr/local/samba/bin/net cache flush >/dev/null 2>&1
}
