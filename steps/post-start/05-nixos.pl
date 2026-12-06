# post-start/05-nixos.pl - NixOS VMs: restart once to hand QEMU the SMBIOS hostname
#
# When the running QEMU lacks the SMBIOS hostname that pre-start/50-nixos.pl
# wrote (the first start of a fresh clone, or a renamed VM), the VM is stopped
# and started again - but only within its first 60 seconds, while the guest is
# still in firmware or the boot loader and nothing in it can be lost. A VM
# that has been up longer is left alone; the name applies on its next start.
#
# The restart's own post-start finds this job still running and leaves the
# remaining steps to it, so they run once, against the restarted VM.
#
#   Guests: VMs      Tags: nixos
package Hook::Step::PostStart::Nixos;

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
    my $host = nixos_hostname(@lines) or return;

    my ($cmdline, $age) = qemu_process();
    return unless defined $cmdline;
    return if index($cmdline, nixos_smbios_value($host)) >= 0;

    if ($age > 60) {
        logmsg("VM $vmid runs without SMBIOS hostname $host (up ${age}s), it applies on the next start");
        return;
    }
    logmsg("VM $vmid: restarting once so QEMU gets SMBIOS hostname $host");
    qm_retry('stop', $vmid) && qm_retry('start', $vmid)
        and logmsg("VM $vmid restarted with SMBIOS hostname $host");
}
