# Hook::Nixos - NixOS VMs (`nixos` tag): identity through SMBIOS, the rest from git.
#
# A NixOS VM gets only its hostname from the hook, as an SMBIOS type 11 OEM
# string that systemd in the guest reads as the credential `system.hostname`.
# On first boot the guest pulls the NixOS config of that name from git
# (github.com/nexed-tech/nixos-config) and configures everything else itself,
# so the steps that change files inside a guest leave NixOS VMs alone.
#
#   is_nixos(@lines)              the VM has the `nixos` tag
#   nixos_hostname(@lines)        lowercase short name (first label) of the
#                                 VM's name, or undef when it isn't a valid
#                                 hostname
#   nixos_smbios_value($host)     the OEM string: io.systemd.credential:system.hostname=<host>
#   nixos_args($cur, $host)       an `args:` value with that string, other
#                                 options in $cur kept
#   qemu_process()                (cmdline, seconds running) of the VM's QEMU,
#                                 or () when it isn't running
#   qm_retry(@args)               `qm @args`, retried while the config is
#                                 locked; true on success
package Hook::Nixos;

use strict;
use warnings;
use Exporter 'import';
use Hook::Log;
use Hook::Guest;

our @EXPORT = qw(is_nixos nixos_hostname nixos_smbios_value nixos_args qemu_process qm_retry);

sub is_nixos {
    return scalar grep { $_ eq 'nixos' } get_tags(@_);
}

sub nixos_hostname {
    my $name = guest_name(@_);
    return undef unless defined $name
        && $name =~ /^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*$/i;
    my ($short) = split /\./, lc $name;
    return $short;
}

sub nixos_smbios_value {
    my ($host) = @_;
    return "io.systemd.credential:system.hostname=$host";
}

sub nixos_args {
    my ($cur, $host) = @_;
    my $want = '-smbios type=11,value=' . nixos_smbios_value($host);
    (my $rest = $cur // '') =~ s/\s*-smbios\s+type=11,value=io\.systemd\.credential:system\.hostname=\S+//g;
    $rest =~ s/^\s+|\s+$//g;
    return length $rest ? "$rest $want" : $want;
}

sub qemu_process {
    my $vmid = vmid();
    open my $pf, '<', "/var/run/qemu-server/$vmid.pid" or return ();
    my $pid = <$pf>;
    close $pf;
    ($pid) = ($pid // '') =~ /(\d+)/ or return ();
    open my $cf, '<', "/proc/$pid/cmdline" or return ();
    local $/;
    my $cmdline = <$cf> // '';
    close $cf;
    $cmdline =~ tr/\0/ /;
    my ($age) = `ps -o etimes= -p $pid 2>/dev/null` =~ /(\d+)/;
    return ($cmdline, $age // 0);
}

sub qm_retry {
    my (@args) = @_;
    my $out = '';
    for my $try (1 .. 10) {
        $out = `qm @args 2>&1`;
        return 1 if $? == 0;
        last unless $out =~ /lock/i;
        sleep 3;
    }
    $out =~ s/\s+$//;
    logmsg("qm @args failed: $out");
    return 0;
}

1;
