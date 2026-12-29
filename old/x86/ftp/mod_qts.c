/*
 * mod_qts: what the proftpd of QTS 4.x did and that of upstream does not.
 *
 * - who may use FTP: the privileges that QTS keeps for each user (appriv)
 * - the users of a domain: winbindd knows their passwords
 * - the recycle bin of the shares.  QTS used libtrash.so with LD_PRELOAD, a
 *   library of glibc that a program of musl cannot load.
 * - EnableUserWanIp and WanIp, which QTS writes into proftpd.conf
 * - what a session sees: it begins in /, where only shares are, and "home" is
 *   there the home of the user, which has the <Directory "/share/%H">
 * - the <Directory> of a share counts for the place on the volume as well
 * - the connection log of QTS (qLogEngined), over its message queue
 *
 * smb.conf is read when a user logs on, because it is out of reach after the
 * chroot.  A change to it reaches the next session.
 */
#include "conf.h"
#include "privs.h"
#ifdef QTS_BINDING
#include "qts_binding.h"
#endif

#include <limits.h>
#include <sys/ipc.h>
#include <sys/msg.h>
#include <sys/wait.h>

#include "qts_ntlm.h"

#define MOD_QTS_VERSION	"mod_qts/1.0"

#define QTS_APPRIV	"/sbin/appriv"
#define QTS_CREATE_HOME	"/sbin/create_home"
/* 4.3.3 takes -q too, but makes nothing then. */
#ifdef QTS_4_3
# define QTS_CREATE_HOME_OPT	"-u"
#else
# define QTS_CREATE_HOME_OPT	"-q"
#endif
#define QTS_GETCFG	"/sbin/getcfg"
#define QTS_SMB_CONF	"/etc/config/smb.conf"
#define QTS_RECYCLE	"@Recycle"
#define QTS_SHARES	"/share"	/* the links to the shares */
#define QTS_HOME	"home"
#define QTS_HOME_VAR	"%H"
#define QTS_TRASH_CONF	"/etc/config/libtrash.conf"
#define QTS_WAIT_SEC	10
#define QTS_MAX_COPIES	1000

/*
 * The queue of qLogEngined and the numbers it knows, as conn_log_tool(1) of
 * QTS lists them and libuLinux_Util sends them
 */
#define QTS_LOG_KEY	1002
#define QTS_LOG_CONN	2	/* the type of the message */
#define QTS_LOG_INFO	0
#define QTS_LOG_WARN	1
#define QTS_LOG_FTP	2	/* the service */
#define QTS_LOG_DELETE	1
#define QTS_LOG_READ	2
#define QTS_LOG_WRITE	3
#define QTS_LOG_MKDIR	5
#define QTS_LOG_RENAME	8
#define QTS_LOG_FAIL	9
#define QTS_LOG_LOGIN	10

/*
 * The whole message is 2628 bytes in QTS 4.2.6, and 260 more in 4.3.3.  What is
 * not named here stays zero.
 */
#ifdef QTS_4_3
# define QTS_LOG_TAIL	260
#else
# define QTS_LOG_TAIL	0
#endif
struct qts_log_msg {
	long mtype;		/* a 32 bit program, as qLogEngined */
	char unused1[1348];
	int32_t level;		/* 1352 */
	char unused2[44];
	char user[65];		/* 1400 */
	char addr[65];
	char computer[65];
	char resource[1025];
	int32_t service;	/* 2620 */
	int32_t action;
#if QTS_LOG_TAIL > 0
	char tail[QTS_LOG_TAIL];
#endif
};
_Static_assert(sizeof(struct qts_log_msg) == 2628 + QTS_LOG_TAIL,
    "layout of qLogEngined");

module qts_module;

struct qts_share {
	const char *path;	/* real path, seen from outside the chroot */
	size_t len;
};

static array_header *qts_shares;	/* only those with a recycle bin */
static const char *qts_ignored = "";	/* extensions, ";" between them */
static const char *qts_root = "";	/* real path of the chroot */
static const char *qts_home;	/* of the user, inside the chroot; or NULL */
static void *qts_top;		/* / while it is read, "home" is to come */

/*
 * Run a program of QTS as root and give back its exit status, or -1 if it did
 * not run, was killed or took too long.
 */
static int
qts_run(char *const argv[])
{
	int i, status;
	pid_t pid, r;

	PRIVS_ROOT
	pid = fork();
	if (pid == 0) {
		int fd = open("/dev/null", O_RDWR);

		if (fd < 0 || dup2(fd, 0) < 0 || dup2(fd, 1) < 0 ||
		    dup2(fd, 2) < 0)
			_exit(126);
		for (fd = 3; fd < 1024; fd++)
			(void)close(fd);
		if (setgid(0) < 0 || setuid(0) < 0)
			_exit(126);
		execv(argv[0], argv);
		_exit(127);
	}
	PRIVS_RELINQUISH
	if (pid < 0)
		return -1;

	/* SIGCHLD belongs to the main loop: ask for this one by its number */
	for (i = 0; i < QTS_WAIT_SEC * 20; i++) {
		r = waitpid(pid, &status, WNOHANG);
		if (r == pid)
			return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
		if (r < 0 && errno != EINTR)
			return -1;
		(void)pr_timer_usleep(50 * 1000);
	}
	PRIVS_ROOT
	(void)kill(pid, SIGKILL);
	PRIVS_RELINQUISH
	(void)waitpid(pid, &status, 0);
	return -1;
}

/*
 * One line for the connection log.  A queue that is full or not there loses
 * it, as with the programs of QTS; the transfer does not wait for the log.
 */
static void
qts_log(int level, int action, const char *user, const char *resource)
{
	struct qts_log_msg msg;
	int id;

	id = msgget(QTS_LOG_KEY, 0);
	if (id < 0)
		return;
	(void)memset(&msg, 0, sizeof(msg));
	msg.mtype = QTS_LOG_CONN;
	msg.level = level;
	sstrncpy(msg.user, user, sizeof(msg.user));
	sstrncpy(msg.addr, pr_netaddr_get_ipstr(session.c->remote_addr),
	    sizeof(msg.addr));
	sstrncpy(msg.resource, resource, sizeof(msg.resource));
	msg.service = QTS_LOG_FTP;
	msg.action = action;
	(void)msgsnd(id, &msg, sizeof(msg) - sizeof(msg.mtype), IPC_NOWAIT);
}

/* Is this switch of QTS on? */
static int
qts_is_on(char *section, char *name)
{
	char *argv[] = { "/bin/sh", "-c", "[ \"`" QTS_GETCFG
	    " \"$0\" \"$1\" -u -d FALSE`\" = TRUE ]", section, name, NULL };

	return qts_run(argv) == 0;
}

/* May this user use FTP?  A program that is missing or fails means no. */
static int
qts_may_use_ftp(uid_t uid)
{
	char id[32];
	char *argv[] = { QTS_APPRIV, "-C", "-u", id, "-f1", NULL };

	(void)snprintf(id, sizeof(id), "%lu", (unsigned long)uid);
	return qts_run(argv) == 0;
}

static void
qts_create_home(uid_t uid)
{
	char id[32];
	char *argv[] = { QTS_CREATE_HOME, QTS_CREATE_HOME_OPT, id, NULL };

	(void)snprintf(id, sizeof(id), "%lu", (unsigned long)uid);
	(void)qts_run(argv);
}

/* "NAME = VALUE" in line: the value, or NULL if it is another parameter */
static char *
qts_value(char *line, const char *name)
{
	char *p;
	size_t len = strlen(name);

	if (strncasecmp(line, name, len) != 0)
		return NULL;
	p = line + len;
	p += strspn(p, " \t");
	if (*p++ != '=')
		return NULL;
	p += strspn(p, " \t");
	if (*p == '"') {
		p++;
		p[strcspn(p, "\"")] = '\0';
	}
	return p;
}

static void
qts_add_share(pool *p, const char *path)
{
	struct qts_share *share;
	char real[PATH_MAX];

	if (realpath(path, real) == NULL || strcmp(real, "/") == 0)
		return;
	share = push_array(qts_shares);
	share->path = pstrdup(p, real);
	share->len = strlen(real);
}

/* Remember the shares of smb.conf that have a recycle bin. */
static void
qts_read_shares(pool *p)
{
	static const char yes[][5] = { "yes", "true", "1" };
	char line[4096], path[PATH_MAX] = "";
	char *s, *value;
	size_t i;
	int bin = FALSE, more;
	FILE *fp;

	qts_shares = make_array(p, 8, sizeof(struct qts_share));
	PRIVS_ROOT
	fp = fopen(QTS_SMB_CONF, "re");
	if (fp == NULL) {
		PRIVS_RELINQUISH
		return;
	}

	do {
		more = fgets(line, sizeof(line), fp) != NULL;
		s = line + (more ? strspn(line, " \t") : 0);
		if (!more || *s == '[') {
			if (bin && path[0] == '/')
				qts_add_share(p, path);
			path[0] = '\0';
			bin = FALSE;
			continue;
		}
		i = strcspn(s, "\r\n");
		while (i > 0 && (s[i - 1] == ' ' || s[i - 1] == '\t'))
			i--;
		s[i] = '\0';
		if ((value = qts_value(s, "path")) != NULL) {
			sstrncpy(path, value, sizeof(path));
		} else if ((value = qts_value(s, "recycle bin")) != NULL) {
			bin = FALSE;
			for (i = 0; i < sizeof(yes) / sizeof(yes[0]); i++)
				bin |= strcasecmp(value, yes[i]) == 0;
		}
	} while (more);
	(void)fclose(fp);
	PRIVS_RELINQUISH
}

/* The extensions that QTS keeps out of the recycle bin */
static void
qts_read_ignored(pool *p)
{
	char line[4096], *value;
	FILE *fp;

	PRIVS_ROOT
	fp = fopen(QTS_TRASH_CONF, "re");
	PRIVS_RELINQUISH
	if (fp == NULL)
		return;
	while (fgets(line, sizeof(line), fp) != NULL) {
		line[strcspn(line, "\r\n")] = '\0';
		value = qts_value(line, "IGNORE_EXTENSIONS");
		if (value != NULL)
			qts_ignored = pstrdup(p, value);
	}
	(void)fclose(fp);
}

static int
qts_is_ignored(const char *path)
{
	const char *ext = strrchr(path, '.'), *p = qts_ignored;
	size_t len;

	if (ext == NULL || strchr(ext, '/') != NULL)
		return FALSE;
	ext++;
	while (*p != '\0') {
		p += strspn(p, "; \t");
		len = strcspn(p, "; \t");
		if (len > 0 && strlen(ext) == len &&
		    strncasecmp(ext, p, len) == 0)
			return TRUE;
		p += len;
	}
	return FALSE;
}

/* The share that the path lies in and is not itself; the longest one counts. */
static const struct qts_share *
qts_find_share(const char *path)
{
	const struct qts_share *share = qts_shares->elts, *found = NULL;
	unsigned int i;

	for (i = 0; i < qts_shares->nelts; i++)
		if (strncmp(path, share[i].path, share[i].len) == 0 &&
		    path[share[i].len] == '/' &&
		    (found == NULL || share[i].len > found->len))
			found = &share[i];
	return found;
}

/* Make the directories that lead to path, below its first base bytes. */
static int
qts_make_dirs(char *path, size_t base)
{
	mode_t mask = umask(0);
	char *p = path + base;
	int ret = 0;

	while (ret == 0 && (p = strchr(p + 1, '/')) != NULL) {
		*p = '\0';
		if (mkdir(path, 0777) < 0 && errno != EEXIST)
			ret = -1;
		*p = '/';
	}
	(void)umask(mask);
	return ret;
}

/*
 * Give the file a name in the recycle bin that is free: a second one of the
 * same name becomes NAME[1].EXT.  link(2) does not replace a file that comes
 * into being between the look and the move; where it is not to be had, the
 * look has to do.
 */
static int
qts_move(pool *p, const char *from, const char *to)
{
	const char *name = strrchr(to, '/') + 1, *ext = strrchr(name, '.');
	const char *dst = to;
	struct stat st;
	char num[16];
	int i;

	if (ext == NULL || ext == name)
		ext = name + strlen(name);
	for (i = 1; i < QTS_MAX_COPIES; i++) {
		if (link(from, dst) == 0)
			return unlink(from);
		if (errno != EEXIST && lstat(dst, &st) < 0 && errno == ENOENT)
			return rename(from, dst);
		(void)snprintf(num, sizeof(num), "[%d]", i);
		dst = pstrcat(p, pstrndup(p, to, ext - to), num, ext, NULL);
	}
	errno = EEXIST;
	return -1;
}

/* Is it the recycle bin, or something in it?  rel starts below the share. */
static int
qts_in_recycle_bin(const char *rel)
{
	size_t len = strlen(QTS_RECYCLE);

	return strncmp(rel, QTS_RECYCLE, len) == 0 &&
	    (rel[len] == '/' || rel[len] == '\0');
}

/* The path as it is outside the chroot, with no link but the last name */
static const char *
qts_full_path(pool *p, const char *path)
{
	const char *base = strrchr(path, '/');
	const char *dir = ".";
	char real[PATH_MAX];

	if (base != NULL)
		dir = base == path ? "/" : pstrndup(p, path, base - path);
	base = base == NULL ? path : base + 1;
	if (realpath(dir, real) == NULL)
		return NULL;
	return pstrcat(p, qts_root, strcmp(real, "/") == 0 ? "" : real, "/",
	    base, NULL);
}

static int
qts_delete(pool *p, const char *path)
{
	const struct qts_share *share;
	const char *full, *rel;
	char *dst;
	size_t root_len = strlen(qts_root);

	full = qts_full_path(p, path);
	if (full == NULL)
		return -1;
	/* the recycle bin of a share that begins above the chroot is not here */
	share = qts_find_share(full);
	if (share == NULL || share->len < root_len)
		return unlink(path);
	rel = full + share->len + 1;
	if (qts_in_recycle_bin(rel) || qts_is_ignored(rel))
		return unlink(path);

	dst = pstrcat(p, share->path + root_len, "/" QTS_RECYCLE "/", rel,
	    NULL);
	if (qts_make_dirs(dst, share->len - root_len) < 0)
		return -1;
	return qts_move(p, path, dst);
}

/* Is the path "home" in /, and there is one? */
static int
qts_is_home(const char *path)
{
	if (qts_home == NULL)
		return FALSE;
	if (*path == '/')
		path++;
	else if (strcmp(pr_fs_getcwd(), "/") != 0)
		return FALSE;
	return strcmp(path, QTS_HOME) == 0;
}

/* "home" is not on the disk: the calls that list a directory add it to /. */
static int
qts_stat(pr_fs_t *fs, const char *path, struct stat *st)
{
	(void)fs;
	return stat(qts_is_home(path) ? qts_home : path, st);
}

static int
qts_lstat(pr_fs_t *fs, const char *path, struct stat *st)
{
	(void)fs;
	return lstat(qts_is_home(path) ? qts_home : path, st);
}

static void *
qts_opendir(pr_fs_t *fs, const char *path)
{
	struct stat st, top;
	DIR *dir = opendir(path);

	(void)fs;
	if (dir != NULL && qts_home != NULL && fstat(dirfd(dir), &st) == 0 &&
	    stat("/", &top) == 0 && st.st_dev == top.st_dev &&
	    st.st_ino == top.st_ino)
		qts_top = dir;
	return dir;
}

static struct dirent *
qts_readdir(pr_fs_t *fs, void *dir)
{
	static struct dirent home;
	struct dirent *d = readdir(dir);

	(void)fs;
	if (d != NULL || dir != qts_top)
		return d;
	qts_top = NULL;
	home.d_ino = 1;
	home.d_reclen = sizeof(home);
	home.d_type = DT_DIR;
	sstrncpy(home.d_name, QTS_HOME, sizeof(home.d_name));
	return &home;
}

static int
qts_closedir(pr_fs_t *fs, void *dir)
{
	(void)fs;
	if (dir == qts_top)
		qts_top = NULL;
	return closedir(dir);
}

/* unlink of the file system of the session */
static int
qts_unlink(pr_fs_t *fs, const char *path)
{
	pool *p = make_sub_pool(session.pool);
	int ret, saved;

	(void)fs;
	pr_pool_tag(p, "mod_qts unlink");
	ret = qts_delete(p, path);
	saved = errno;
	destroy_pool(p);
	errno = saved;
	return ret;
}

/* The home as the session will see it, if the user has one */
static void
qts_find_home(void)
{
	static const char top[] = QTS_SHARES "/";
	const char *dir = session.user_homedir;
	struct stat st;
	int found;

	if (dir == NULL || strncmp(dir, top, sizeof(top) - 1) != 0 ||
	    dir[sizeof(top) - 1] == '\0' || !qts_is_on("Samba", "HomeLink"))
		return;
	PRIVS_ROOT
	found = stat(dir, &st) == 0 && S_ISDIR(st.st_mode) &&
	    lstat(QTS_SHARES "/" QTS_HOME, &st) < 0;
	PRIVS_RELINQUISH
	if (found)
		qts_home = pstrdup(session.pool, dir + sizeof(top) - 2);
}

static int
qts_shorter_dir(const void *a, const void *b)
{
	size_t x = strlen((*(config_rec *const *)a)->name);
	size_t y = strlen((*(config_rec *const *)b)->name);

	return (x > y) - (x < y);
}

/*
 * QTS writes <Directory "/share/NAME">, which is a link, and denies the volume
 * itself, but ProFTPD looks for the real path.  Give the sections of the
 * shares a second name, the real one.  The first of the list that fits counts,
 * so they go before the volume, and the longest before the others.
 */
static void
qts_add_real_dirs(void)
{
	array_header *dirs = make_array(session.pool, 16, sizeof(config_rec *));
	config_rec *c, *copy, **dir;
	char real[PATH_MAX];
	int found;
	unsigned int i;

	for (c = (config_rec *)main_server->conf->xas_list; c; c = c->next) {
		if (c->config_type != CONF_DIR)
			continue;
		if (strcmp(c->name, QTS_SHARES "/" QTS_HOME_VAR) == 0) {
			if (qts_home == NULL)
				continue;
			c->name = pstrcat(main_server->pool, QTS_SHARES,
			    qts_home, NULL);
		}
		PRIVS_ROOT
		found = realpath(c->name, real) != NULL;
		PRIVS_RELINQUISH
		if (!found || strcmp(real, c->name) == 0)
			continue;
		copy = palloc(main_server->pool, sizeof(*copy));
		*copy = *c;
		copy->name = pstrdup(main_server->pool, real);
		copy->next = copy->prev = NULL;
		*(config_rec **)push_array(dirs) = copy;
	}

	dir = dirs->elts;
	qsort(dir, dirs->nelts, sizeof(*dir), qts_shorter_dir);
	for (i = 0; i < dirs->nelts; i++)
		(void)xaset_insert(main_server->conf, (xasetmember_t *)dir[i]);
}

/* A session begins in /, not in the home, unless DefaultChdir is there. */
static void
qts_begin_in_top(void)
{
	const char *root;

	root = get_param_ptr(main_server->conf, "DefaultRoot", FALSE);
	/* mod_auth puts a slash at the end of it */
	if (root != NULL && strcmp(root, QTS_SHARES "/") == 0 &&
	    find_config(main_server->conf, CONF_PARAM, "DefaultChdir",
	    FALSE) == NULL)
		(void)add_config_param_set(&main_server->conf, "DefaultChdir",
		    1, pstrdup(main_server->pool, QTS_SHARES "/"));
}

/* After the password was right, and before the chroot */
static void
qts_auth_ev(const void *data, void *user_data)
{
	/* mod_auth hands over the variable that it looks at next */
	int *code = (int *)(uintptr_t)data;

	(void)user_data;
	if (*code != PR_AUTH_OK && *code != PR_AUTH_OK_NO_PASS)
		return;
	if (!qts_may_use_ftp(session.login_uid)) {
		pr_log_auth(PR_LOG_NOTICE, MOD_QTS_VERSION
		    ": %s may not use FTP", session.user);
		*code = PR_AUTH_DISABLEDPWD;
		return;
	}
	qts_create_home(session.login_uid);
	qts_find_home();
	qts_add_real_dirs();
	qts_begin_in_top();
}

static void
qts_chroot_ev(const void *data, void *user_data)
{
	char real[PATH_MAX];

	(void)user_data;
	if (data != NULL && realpath(data, real) != NULL &&
	    strcmp(real, "/") != 0)
		qts_root = pstrdup(session.pool, real);
}

/* An anonymous user has no authentication code, so not in qts_auth_ev(). */
MODRET
qts_pre_pass(cmd_rec *cmd)
{
	if (qts_is_on("Network Recycle Bin", "Enable")) {
		qts_read_ignored(session.pool);
		qts_read_shares(session.pool);
	}
	return PR_DECLINED(cmd);
}

MODRET
qts_post_pass(cmd_rec *cmd)
{
	pr_fs_t *fs;

	/* no such place outside /share */
	if (strcmp(qts_root, QTS_SHARES) != 0)
		qts_home = NULL;
	if (qts_home == NULL && (qts_shares == NULL || qts_shares->nelts == 0))
		return PR_DECLINED(cmd);
	fs = pr_register_fs(session.pool, "qts", "/");
	if (fs == NULL) {
		pr_log_pri(PR_LOG_ERR, MOD_QTS_VERSION ": no recycle bin and home: %s",
		    strerror(errno));
		pr_session_disconnect(&qts_module,
		    PR_SESS_DISCONNECT_MODULE_ACL, NULL);
		return PR_DECLINED(cmd);
	}
	if (qts_shares != NULL && qts_shares->nelts > 0)
		fs->unlink = qts_unlink;
	if (qts_home != NULL) {
		fs->stat = qts_stat;
		fs->lstat = qts_lstat;
		fs->opendir = qts_opendir;
		fs->readdir = qts_readdir;
		fs->closedir = qts_closedir;
	}
	return PR_DECLINED(cmd);
}

static const char *
qts_arg_path(cmd_rec *cmd)
{
	const char *path;

	path = dir_canonical_path(cmd->tmp_pool,
	    pr_fs_decode_path(cmd->tmp_pool, cmd->arg));
	return path != NULL ? path : cmd->arg;
}

/* The commands with a path, and whether they make or remove a name */
static const struct {
	const char *command;
	int changes;
} qts_path_cmds[] = {
	{ C_CWD, FALSE },	{ C_XCWD, FALSE },	{ C_LIST, FALSE },
	{ C_NLST, FALSE },	{ C_STAT, FALSE },	{ C_MLSD, FALSE },
	{ C_MLST, FALSE },	{ C_RETR, FALSE },	{ C_SIZE, FALSE },
	{ C_MDTM, FALSE },	{ C_RNFR, FALSE },	{ C_RNTO, TRUE },
	{ C_STOR, TRUE },	{ C_STOU, TRUE },	{ C_APPE, TRUE },
	{ C_DELE, TRUE },	{ C_MKD, TRUE },	{ C_XMKD, TRUE },
	{ C_RMD, TRUE },	{ C_XRMD, TRUE },
};

/* Does the command name an entry of / itself?  STOU goes where we are. */
static int
qts_in_top(cmd_rec *cmd)
{
	const char *path;

	if (*cmd->arg == '\0' || strcasecmp(cmd->argv[0], C_STOU) == 0)
		return strcmp(pr_fs_getcwd(), "/") == 0;
	path = qts_arg_path(cmd);
	return *path == '/' && strrchr(path, '/') == path;
}

/* "home" or "home/...", from /: the same below the home, else NULL */
static char *
qts_below_home(pool *p, const char *path)
{
	size_t len = strlen(QTS_HOME);

	if (*path == '/')
		path += strspn(path, "/");
	else if (strcmp(pr_fs_getcwd(), "/") != 0)
		return NULL;
	if (strncmp(path, QTS_HOME, len) != 0 ||
	    (path[len] != '\0' && path[len] != '/'))
		return NULL;
	return pstrcat(p, qts_home, path + len, NULL);
}

/* Some handlers take the path from arg, some from argv: change both. */
static void
qts_replace_home(cmd_rec *cmd)
{
	const char *name = cmd->argv[0];
	char *path = cmd->arg, *full, *word;
	unsigned int i = 1;
	int options = strcasecmp(name, C_LIST) == 0 ||
	    strcasecmp(name, C_NLST) == 0 || strcasecmp(name, C_STAT) == 0;

	while (options && *path == '-') {
		path += strcspn(path, " ");
		path += strspn(path, " ");
		i++;
	}
	if (i >= cmd->argc || (full = qts_below_home(cmd->pool, path)) == NULL)
		return;
	word = qts_below_home(cmd->pool, cmd->argv[i]);
	if (word == NULL)
		return;
	cmd->arg = pstrcat(cmd->pool, pstrndup(cmd->pool, cmd->arg,
	    path - cmd->arg), full, NULL);
	cmd->argv[i] = word;
}

MODRET
qts_pre_any(cmd_rec *cmd)
{
	unsigned int i, n = sizeof(qts_path_cmds) / sizeof(qts_path_cmds[0]);

	if (cmd->arg == NULL || strcmp(qts_root, QTS_SHARES) != 0)
		return PR_DECLINED(cmd);
	for (i = 0; i < n; i++)
		if (strcasecmp(cmd->argv[0], qts_path_cmds[i].command) == 0)
			break;
	if (i == n)
		return PR_DECLINED(cmd);

	/* / is in the memory of the NAS and holds only the shares. */
	if (qts_path_cmds[i].changes && qts_in_top(cmd)) {
		pr_response_add_err(R_550, "%s: Forbidden filename", cmd->arg);
		return PR_ERROR(cmd);
	}
	if (qts_home != NULL)
		qts_replace_home(cmd);
	return PR_DECLINED(cmd);
}

/* The password was right, and the privileges too: qts_auth_ev() */
MODRET
qts_log_login(cmd_rec *cmd)
{
	qts_log(QTS_LOG_INFO, QTS_LOG_LOGIN, session.user, "---");
	return PR_DECLINED(cmd);
}

/* qShield blocks an address after too many of these. */
MODRET
qts_log_fail(cmd_rec *cmd)
{
	const char *user;

	user = pr_table_get(session.notes, "mod_auth.orig-user", NULL);
	qts_log(QTS_LOG_WARN, QTS_LOG_FAIL, user != NULL ? user : "---",
	    "---");
	return PR_DECLINED(cmd);
}

/* The commands that the log of QTS names, after they worked */
static const struct {
	const char *command;
	int action;
	const char *suffix;
} qts_logged[] = {
	{ C_RETR,	QTS_LOG_READ,	"" },
	{ C_STOR,	QTS_LOG_WRITE,	"" },
	{ C_APPE,	QTS_LOG_WRITE,	"" },
	{ C_DELE,	QTS_LOG_DELETE,	"" },
	{ C_RMD,	QTS_LOG_DELETE,	"/" },
	{ C_XRMD,	QTS_LOG_DELETE,	"/" },
	{ C_MKD,	QTS_LOG_MKDIR,	"/" },
	{ C_XMKD,	QTS_LOG_MKDIR,	"/" },
};

MODRET
qts_log_file(cmd_rec *cmd)
{
	unsigned int i;

	for (i = 0; i < sizeof(qts_logged) / sizeof(qts_logged[0]); i++)
		if (strcasecmp(cmd->argv[0], qts_logged[i].command) == 0) {
			qts_log(QTS_LOG_INFO, qts_logged[i].action,
			    session.user, pstrcat(cmd->tmp_pool,
			    qts_arg_path(cmd), qts_logged[i].suffix, NULL));
			break;
		}
	return PR_DECLINED(cmd);
}

/* RNTO leaves only the new name behind. */
MODRET
qts_pre_rnto(cmd_rec *cmd)
{
	if (session.xfer.path != NULL)
		(void)pr_table_add_dup(cmd->notes, "mod_qts.from",
		    session.xfer.path, 0);
	return PR_DECLINED(cmd);
}

MODRET
qts_log_rnto(cmd_rec *cmd)
{
	const char *from = pr_table_get(cmd->notes, "mod_qts.from", NULL);

	if (from != NULL)
		qts_log(QTS_LOG_INFO, QTS_LOG_RENAME, session.user,
		    pstrcat(cmd->tmp_pool, from, " to ", qts_arg_path(cmd),
		    NULL));
	return PR_DECLINED(cmd);
}

/* usage: EnableUserWanIp TRUE|FALSE.  QTS writes WanIp only with TRUE. */
MODRET
qts_set_enable(cmd_rec *cmd)
{
	CHECK_ARGS(cmd, 1);
	CHECK_CONF(cmd, CONF_ROOT | CONF_VIRTUAL | CONF_GLOBAL);
	if (get_boolean(cmd, 1) < 0)
		CONF_ERROR(cmd, "expected TRUE or FALSE");
	return PR_HANDLED(cmd);
}

/* usage: WanIp [ADDRESS], the same as MasqueradeAddress */
MODRET
qts_set_wan_ip(cmd_rec *cmd)
{
	const pr_netaddr_t *addr;
	config_rec *c;

	CHECK_CONF(cmd, CONF_ROOT | CONF_VIRTUAL | CONF_GLOBAL);
	if (cmd->argc < 2 || *(char *)cmd->argv[1] == '\0')
		return PR_HANDLED(cmd);
	addr = pr_netaddr_get_addr(cmd->server->pool, cmd->argv[1], NULL);
	/* a name that is not known yet is looked up again later */
	if (addr == NULL && errno != ENOENT)
		CONF_ERROR(cmd, "cannot resolve the address");
	c = add_config_param("MasqueradeAddress", 2, NULL, NULL);
	c->argv[0] = (void *)(uintptr_t)addr;
	c->argv[1] = pstrdup(c->pool, cmd->argv[1]);
	return PR_HANDLED(cmd);
}

/*
 * mod_auth_unix finds no password for a user of a domain.
 */
MODRET
qts_auth_domain(cmd_rec *cmd)
{
	int ok;

	if (qts_is_local_user(cmd->argv[0]))
		return PR_DECLINED(cmd);
	PRIVS_ROOT
	ok = qts_domain_login(cmd->argv[0], cmd->argv[1]);
	PRIVS_RELINQUISH
	if (!ok)
		return PR_ERROR_INT(cmd, PR_AUTH_BADPWD);
	session.auth_mech = "mod_qts.c";
	return PR_HANDLED(cmd);
}

static int
qts_sess_init(void)
{
#ifdef QTS_BINDING
	if (session.c != NULL && !qts_binding_allows_fd("FTP", session.c->rfd)) {
		pr_log_pri(PR_LOG_NOTICE, "%s is not an address for FTP",
		    pr_netaddr_get_ipstr(session.c->local_addr));
		pr_session_disconnect(&qts_module, PR_SESS_DISCONNECT_CONFIG_ACL,
		    NULL);
	}
#endif
	pr_event_register(&qts_module, "mod_auth.authentication-code",
	    qts_auth_ev, NULL);
	pr_event_register(&qts_module, "core.chroot", qts_chroot_ev, NULL);
	/* else only the module that knew the uid is asked for the password */
	return pr_auth_add_auth_only_module("mod_qts.c");
}

static conftable qts_conftab[] = {
	{ "EnableUserWanIp",	qts_set_enable,	NULL },
	{ "WanIp",		qts_set_wan_ip,	NULL },
	{ NULL }
};

static cmdtable qts_cmdtab[] = {
	{ PRE_CMD,	C_ANY,	G_NONE,	qts_pre_any,	FALSE,	FALSE, 0 },
	{ PRE_CMD,	C_PASS,	G_NONE,	qts_pre_pass,	FALSE,	FALSE, 0 },
	{ POST_CMD,	C_PASS,	G_NONE,	qts_post_pass,	FALSE,	FALSE, 0 },
	{ LOG_CMD,	C_PASS,	G_NONE,	qts_log_login,	FALSE,	FALSE, 0 },
	{ LOG_CMD_ERR,	C_PASS,	G_NONE,	qts_log_fail,	FALSE,	FALSE, 0 },
	{ PRE_CMD,	C_RNTO,	G_NONE,	qts_pre_rnto,	FALSE,	FALSE, 0 },
	{ LOG_CMD,	C_RNTO,	G_NONE,	qts_log_rnto,	FALSE,	FALSE, 0 },
	{ LOG_CMD,	C_RETR,	G_NONE,	qts_log_file,	FALSE,	FALSE, 0 },
	{ LOG_CMD,	C_STOR,	G_NONE,	qts_log_file,	FALSE,	FALSE, 0 },
	{ LOG_CMD,	C_APPE,	G_NONE,	qts_log_file,	FALSE,	FALSE, 0 },
	{ LOG_CMD,	C_DELE,	G_NONE,	qts_log_file,	FALSE,	FALSE, 0 },
	{ LOG_CMD,	C_RMD,	G_NONE,	qts_log_file,	FALSE,	FALSE, 0 },
	{ LOG_CMD,	C_XRMD,	G_NONE,	qts_log_file,	FALSE,	FALSE, 0 },
	{ LOG_CMD,	C_MKD,	G_NONE,	qts_log_file,	FALSE,	FALSE, 0 },
	{ LOG_CMD,	C_XMKD,	G_NONE,	qts_log_file,	FALSE,	FALSE, 0 },
	{ 0, NULL }
};

static authtable qts_authtab[] = {
	{ 0,	"auth",	qts_auth_domain },
	{ 0,	NULL }
};

module qts_module = {
	NULL, NULL,
	0x20,			/* API of the modules */
	"qts",
	qts_conftab,
	qts_cmdtab,
	qts_authtab,
	NULL,			/* module initialization */
	qts_sess_init,
	MOD_QTS_VERSION
};
