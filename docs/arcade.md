# Arcade table

A cocktail table with a Dell laptop running [Batocera](https://batocera.org). Nix does not
manage it. `modules/arcade.nix` does two things from this host:

- `arcade-pull` copies the saves and `batocera.conf` to `/var/lib/arcade/data` every hour the
  table is on. The nightly restic run picks them up from there.
- Home Assistant gets a sensor for the running game and two actions, `rest_command.arcade_notify`
  and `rest_command.arcade_reload_games`.

The table being off is normal and does not alert. If it is on and the copy fails, the
`UnitFailed` alert fires.

Games come from [RomM](romm.md), which has its own backup.

## Setup

1. Give the table a fixed IP in UniFi and set it in `hosts/homelab/default.nix`:

   ```nix
   homelab.arcade.address = "192.168.1.x";
   ```

2. After the deploy, create the SSH key and add it to the table. The default password is `linux`.
   With security enforced, it is shown in the table's system settings.

   ```bash
   systemctl start arcade-pull
   ssh-copy-id -f -i /var/lib/arcade/id_ed25519.pub root@192.168.1.x
   systemctl start arcade-pull
   journalctl -u arcade-pull
   ```

   The first start fails if the table is on, because the key is not there yet.

3. For Home Assistant, turn on public web API access in the table's menu and reboot it. The API
   has no login. Then add this to `/var/lib/home-assistant/configuration.yaml` and restart
   the container:

   ```yaml
   homeassistant:
     packages: !include_dir_named packages
   ```

## After reflashing the table

The table gets a new SSH host key, so remove the old one and add our key again:

```bash
rm /var/lib/arcade/known_hosts
ssh-copy-id -f -i /var/lib/arcade/id_ed25519.pub root@192.168.1.x
```

## Restore

Quit any running game first, then:

```bash
rsync -rt -e "ssh -i /var/lib/arcade/id_ed25519" /var/lib/arcade/data/saves root@192.168.1.x:/userdata/
```

For an older version, restore `/var/lib/arcade` from restic as in [backups.md](backups.md).
