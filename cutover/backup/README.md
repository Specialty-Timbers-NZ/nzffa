# Weekly backups

`backup` downloads a copy of the new website to your Mac: its database, its
settings and keys, and its uploaded files. It only reads from the server, and
visitors won't notice it. `restore` checks a copy, or puts it back.

Run it once a week, and before each update of the site. SiteHost's daily backup
of the whole server is for everyday mishaps. This one is for losing the server
or the SiteHost account.

## Every week

In Terminal, in this folder:

    ./backup

It ends with **BACKED UP** and the folder's name. If it ends with **NOT BACKED
UP**, it says why. Nothing is lost: run it again, and it carries on with the
files it already has. If it says **CHECK THIS**, something looks odd, such as a
database half the size of last week's. Find out why before relying on it.

The first backup copies every uploaded file, about 6 GB. Later ones copy only new
files, and share the rest with the backup before, so they take little room. Any
of them can still be deleted without harming the others.

It keeps the newest 8, and one for each of the last 12 months. It lists any
older ones, and deletes them only if you type `yes`.

## Setting it up

1. **Encrypt the disk.** Backups hold members' names, addresses and orders, and
   the site's keys. Turn on FileVault in System Settings > Privacy & Security.
   `backup` refuses a disk that isn't encrypted. An encrypted external drive
   works too, if it's formatted as APFS.
2. **Make a database login that can only read.** On the server, in MySQL, with a
   password of its own:

       CREATE USER 'backup'@'localhost' IDENTIFIED BY '...';
       GRANT SELECT, SHOW VIEW, TRIGGER ON the_database.* TO 'backup'@'localhost';

   Put the login in a file in your home folder on the server, such as
   `.backup.cnf`, and run `chmod 600 .backup.cnf` so only you can read it:

       [client]
       user=backup
       password=...

3. **Check what your server login can read.** It needs to read the uploaded files
   and the settings files, and the server needs `rsync` (`apt install rsync`).
4. **Fill in the settings.** Copy `backup.conf.example` to `backup.conf` and fill
   it in. It holds no passwords, and git ignores it.
5. **Run `./backup`, then try a restore** (below). A backup nobody has restored
   may not work.

Keep a second copy on another encrypted drive, kept somewhere else. Time
Machine does it if the drive is encrypted.

## Putting it back

`restore` never writes over anything: the database has to be empty, and so do the
folders. To check a backup:

    ./restore check "$HOME/Backups/Specialty Timbers/2027-03-01-090000"

To restore onto a server, copy `restore` and the backup's folder there, and put
the site's code on it from GitHub. Then, on the server:

1. Make an empty database: `CREATE DATABASE new_name CHARACTER SET utf8mb4;`
2. Load it, using a file like `.backup.cnf` whose login can write to it:

       ./restore database BACKUP LOGIN_FILE new_name

3. Put the files back into empty folders:

       ./restore uploads  BACKUP /path/to/site/storage
       ./restore settings BACKUP /path/to/a/new/folder

4. Move the settings files to where they belong in the site, and change
   `database.yml` if the database has a new name or login.
5. Make the site's own login the owner of the uploaded files (`chown -R`), start the
   site, and look at a few pages, a picture, and the admin.

**For a practice restore,** use a spare server or a copy of the site that can't
send emails, take payments or reach Xero: it has real members in it. Delete it
afterwards.

## What's been tried

On 2 January 2027, on a Mac with a made-up club's database on MySQL 8.4: all 60
tables and 310 files came back the same. It also stopped when the database copy
was cut short, the login was wrong, a key file was missing or the connection
failed. Not yet tried: a real server over SSH, or a site of the real size.
