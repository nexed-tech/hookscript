# pre-start/50-nixos.pl - NixOS VMs (`nixos` tag): hostname into SMBIOS
#
# Writes the VM's short name into its config as an SMBIOS type 11 OEM string:
#   args: -smbios type=11,value=io.systemd.credential:system.hostname=<name>
# systemd in the guest turns that into the hostname, and the guest's
# first-boot bootstrap pulls the NixOS config of that name from git. Other
# options on the `args:` line are kept. See Hook::Nixos.
#
# QEMU has already read the config by the time pre-start runs, so a change
# made here only reaches the guest on the next start: post-start/05-nixos.pl
# restarts a VM that was just started without it.
#
#   Guests: VMs      Tags: nixos
package Hook::Step::PreStart::Nixos;

use strict;
use warnings;
use Hook;

return {
    name  => 'nixos',
    types => ['qemu'],
    run   => \&run,
};

sub run {
    my @lines = read_config();
    return unless is_nixos(@lines);
    my $vmid = vmid();
    my $host = nixos_hostname(@lines);
    unless ($host) {
        logmsg("VM $vmid has no usable name ('" . (guest_name(@lines) // '') . "'), no SMBIOS hostname");
        return;
    }

    edit_config(sub {
        my ($lines) = @_;
        my ($i) = grep { $lines->[$_] =~ /^args:/ } 0 .. $#$lines;
        my $cur = defined $i ? ($lines->[$i] =~ /^args:\s*(.*?)\s*$/)[0] : '';
        my $new = nixos_args($cur, $host);
        return 0 if $new eq $cur;
        if (defined $i) {
            $lines->[$i] = "args: $new\n";
        } else {
            append_line($lines, "args: $new\n");
        }
        logmsg("VM $vmid: SMBIOS hostname set to $host");
        return 1;
    });
}
