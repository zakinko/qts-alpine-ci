# The interfaces SMB is bound to, with commas; nothing means all.
_bound_interfaces()
{
	/sbin/getcfg global "service binding interfaces" -d "" -f $CONFIG
}

_del_interfaces()
{
	local item
	for item in "interfaces" "bind interfaces only"; do
		/sbin/setcfg -e global "$item" -f $CONFIG
	done
}

# The samba of Alpine does not know "service binding interfaces", which
# libsmb_api.so and libuLinux_config read and write.  It stays as it is, the
# items samba does know are made from it at every start.
_apply_service_binding()
{
	local sb_ifaces="`_bound_interfaces`"
	# "selected" without a list is a setting that got lost, do not listen
	# everywhere because of it
	if [ -z "$sb_ifaces" ] && [ "`/sbin/getcfg smb "ifaces scope" -d "all" -f "${SMB_SERVICE_CONFIG}"`" = "selected" ]; then
		sb_ifaces="lo"
	fi
	if [ -z "$sb_ifaces" ]; then
		_del_interfaces
		/bin/rm -f $SMB_BIND_ADDRS
		return 0
	fi

	# smbpasswd, winbindd and the services of the NAS come over lo
	case ",${sb_ifaces}," in
	*,lo,*) ;;
	*) sb_ifaces="lo,${sb_ifaces}" ;;
	esac
	/sbin/setcfg global "interfaces" "$sb_ifaces" -f "${CONFIG}"
	/sbin/setcfg global "bind interfaces only" yes -f "${CONFIG}"
	/sbin/setcfg smb "applied interfaces" "$sb_ifaces" -f "${SMB_SERVICE_CONFIG}"
	_service_binding_addrs > $SMB_BIND_ADDRS
}

# _migrate_service_binding_interfaces takes "interfaces" for the setting of an
# old firmware.  Remove the one _apply_service_binding has written first, or a
# binding that was taken off comes back.
_drop_applied_binding()
{
	local applied=`/sbin/getcfg smb "applied interfaces" -d "" -f "${SMB_SERVICE_CONFIG}"`
	[ -n "$applied" ] || return 0

	if [ "`/sbin/getcfg global "interfaces" -d "" -f "${CONFIG}"`" = "$applied" ]; then
		_del_interfaces
	fi
	/sbin/setcfg -e smb "applied interfaces" -f "${SMB_SERVICE_CONFIG}"
}

# The addresses of the interfaces SMB is bound to.
_service_binding_addrs()
{
	local iface
	for iface in `_bound_interfaces | /bin/tr ',' ' '`; do
		/bin/ip -o addr show dev "$iface" 2>/dev/null | /bin/awk '{ print $2, $4 }'
	done
}

# smbd listens on the addresses the interfaces had when it was started, QNAP's
# listened on all and looked at each connection.  hostname.sh comes here when
# an address has changed.
_rebind_smbd()
{
	[ -f $SMB_BIND_ADDRS ] || return 0
	[ -n "`pidof smbd`" ] || return 0
	[ "`_service_binding_addrs`" != "`/bin/cat $SMB_BIND_ADDRS`" ] || return 0

	echo "The addresses of the service binding have changed, restart smbd."
	/sbin/daemon_mgr smbd stop "$smbd_bin"
	/bin/kill -TERM `pidof smbd` 2>/dev/null
	check_process_killed "smbd"
	_service_binding_addrs > $SMB_BIND_ADDRS
	/sbin/daemon_mgr smbd start "$smbd_bin -l /var/log -D -s ${CONFIG}"
}

# smbd asks for the address of its own name at every connection.  When
# /etc/hosts does not have it, the client waits for DNS to time out.
_add_own_name_to_hosts()
{
	local name=`/bin/hostname`
	[ -n "$name" ] || return 0
	/bin/awk -v name="$name" '
		{ sub(/#.*/, ""); for (i = 2; i <= NF; i++) if ($i == name) found = 1 }
		END { exit !found }
	' /etc/hosts && return 0
	echo "127.0.1.1 $name" >> /etc/hosts
}
