/*
 * idhd.so: IdentityHD() of libuLinux_Storage for the disks of qemu.  Test only, never in the firmware.
 *
 * The original sends the SCSI command 0x0c, which only the driver of the Marvell controller of the real
 * machine (mv_sata.ko) knows.  AHCI refuses it, and then the serial number that QTS writes to the disk
 * and compares later is whatever was on the stack: it takes its own disk for a foreign one.
 * Here the same 512 bytes come from HDIO_GET_IDENTITY (linux/hdreg.h).
 */
#define HDIO_GET_IDENTITY	0x030d
#define O_NONBLOCK		04000	/* asm-generic/fcntl.h */

extern int open64(const char *, int, ...);
extern int ioctl(int, unsigned long, ...);
extern int close(int);

/* the kernel has put the strings in reading order; the disk sends them with the bytes of a word swapped */
static void
swab_words(unsigned char *id, int from, int to)
{
	int i;
	unsigned char c;

	for (i = from * 2; i <= to * 2; i += 2) {
		c = id[i];
		id[i] = id[i + 1];
		id[i + 1] = c;
	}
}

int
IdentityHD(const char *dev, unsigned char *id)
{
	int fd, rc;

	if ((fd = open64(dev, O_NONBLOCK)) == -1)
		return -1;
	rc = ioctl(fd, HDIO_GET_IDENTITY, id);
	close(fd);
	if (rc != 0)
		return -1;
	swab_words(id, 10, 19);		/* words of IDENTIFY DEVICE: serial number, */
	swab_words(id, 23, 26);		/* firmware revision, */
	swab_words(id, 27, 46);		/* model number */
	return 0;
}
