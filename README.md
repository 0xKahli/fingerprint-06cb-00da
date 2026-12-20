# Synaptics 06cb:00da fingerprint reader on Arch Linux

One script to set up the fingerprint reader in the ThinkPad E14 Gen 2 (and
other laptops with USB ID `06cb:00da`), which stock `libfprint` does not support.

## Install

1. In a browser, download **`r16sf12w.exe`** from Lenovo support (search for
   `DS541506`) to `~/Downloads`. Lenovo blocks scripted downloads. Don't run it.
2. Run, as your normal user:

   ```sh
   ./install.sh --check   # optional: checks only, changes nothing
   ./install.sh
   ```

The script:

1. checks the sensor and the Lenovo file's SHA-256 before changing anything
2. installs the build tools
3. removes `libfprint`, `fprintd` and `pam-fprint-grosshack`, if installed
   (`fprintd` is installed again later)
4. builds and installs the patched driver, and tests the sensor
5. enrolls your right index finger and verifies it
6. turns on fingerprint for `sudo`, tests it, and undoes that change if the test fails

Use `--no-enroll` or `--no-sudo` to skip those steps. `./install.sh --help`
lists all options.

## If it stops working

```sh
sudo systemctl restart tudor-host-launcher fprintd
```

If that doesn't help, for example after a system update, run `./install.sh`
again to rebuild. Keep `r16sf12w.exe` for this.

## Uninstall

```sh
./uninstall.sh
```

## Good to know

- This is an unofficial driver. It runs Synaptics' Windows DLLs in a Linux
  wrapper, inside a privileged service.
- The driver source is pinned to one commit in `scripts/common.sh`. Review any
  newer version before changing it.
- Login managers such as SDDM are left alone: a fingerprint login can't unlock
  GNOME Keyring or KWallet.
- If you dual boot, you may need to set up Windows Hello again.
- The Lenovo installer and Synaptics DLLs are proprietary and are not included.
  Don't commit them.

## Credits

- [synaTudor](https://github.com/Popax21/synaTudor) by Popax21
- [synaptics-00da-linux](https://github.com/francescomcrtl/synaptics-00da-linux)
  by francescomcrtl, with the fixes from
  [PR #6](https://github.com/francescomcrtl/synaptics-00da-linux/pull/6) by AlexCoder23
