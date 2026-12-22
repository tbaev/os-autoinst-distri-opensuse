# SUSE's openQA tests
#
# Copyright 2026 SUSE LLC
# SPDX-License-Identifier: FSFAP

# Package: netcat-openbsd git-core chrony gcc sudo wget python3 haveged
# python3-pip python3-devel python3-pytest podman docker jq rsync unzip which
# Summary: Install the base packages of the PC tools image on a Minimal-VM image
#
# Maintainer: QE-C team <qa-c@suse.de>

use Mojo::Base 'opensusebasetest';
use testapi;
use serial_terminal 'select_serial_terminal';
use utils 'zypper_call';
use publiccloud::utils 'get_python_exec';
use bootloader_setup 'change_grub_config';

sub record_facts {
    my %facts = (
        'python3 programs' => 'ls -1 /usr/bin/python3*',
        'SELinux' => 'getenforce',
        'root filesystem' => 'df -h /',
        'block devices' => 'lsblk',
        'wget' => 'wget --version | head -n1',
        'packages' => 'rpm -q psmisc hostname xz patch gpg2',
    );
    for my $title (sort keys %facts) {
        record_info($title, script_output("$facts{$title} 2>&1", proceed_on_failure => 1));
    }
}

sub run {
    select_serial_terminal;

    record_facts();

    # The package names come from data/autoyast_sle15/pc_tools.xml.
    # SLE 16 replaces ntp with chrony.
    # The Minimal-VM image does not contain which. The Google Cloud SDK
    # installer and the publiccloud CLI tests need it.
    my $python_pkg = get_python_exec() =~ s/^python(\d+)\.(\d+)$/python$1$2/r;
    my @packages = (
        qw(netcat-openbsd git-core chrony gcc sudo wget python3 haveged),
        map({ "$python_pkg-$_" } qw(pip devel pytest)),
        qw(podman docker jq rsync unzip which),
    );

    # Install each package separately. Thus the result shows all missing packages.
    my @missing = grep { zypper_call("in $_", exitcode => [0, 104], timeout => 600) == 104 } @packages;
    record_info('missing', join("\n", @missing) || 'none', result => @missing ? 'fail' : 'ok');

    # jeos/host_config sets GRUB_TIMEOUT=-1. The consumers set KEEP_GRUB_TIMEOUT=1
    # and do not press a key in GRUB. Use the timeout of pc_tools.xml.
    change_grub_config('=.*', '=1', '^GRUB_TIMEOUT=', '', 1);
}

sub test_flags {
    return {fatal => 1, milestone => 1};
}

1;

=head1 Discussion

Prototype for poo#206424. On SLE 15-SP7 the AutoYaST profile
data/autoyast_sle15/pc_tools.xml installs the base packages of the PC tools
image. A Minimal-VM image does not use AutoYaST. This module installs these
packages instead, before publiccloud/prepare_tools.

The module records facts about the image first and does not change the system
for them. The module does not fail when a package is missing. It records the
missing packages.

At the end, the module sets the GRUB timeout to 1 second, as pc_tools.xml does.

=cut
