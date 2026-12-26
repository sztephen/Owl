# One authorized process per running copy of Owl. The connected socket is
# the only control channel. No command, path or option is accepted over it.
use strict;
use warnings;
use IO::Socket::UNIX;
%ENV = (PATH => '/usr/bin:/usr/sbin:/bin:/sbin', LC_ALL => 'C');
my ($pid) = ($ARGV[0] // '') =~ /\A([1-9][0-9]{0,8})\z/;
my ($name) = ($ARGV[1] // '') =~ m{\A(/private/tmp/owl-[a-zA-Z0-9_]{10})\z};
die "Invalid session" unless $pid && $name;
# A package variable stays open through END, so Owl sees the connection
# close only after sleep has been restored.
our $channel = IO::Socket::UNIX->new(Type => SOCK_STREAM, Peer => "$name/control") or die "No session";
# Darwin SOL_LOCAL / LOCAL_PEERPID. Only serve the originating process.
my $peer = getsockopt($channel,0,2);
die "Wrong session" unless defined($peer) && unpack('i',$peer) == $pid;
sub sleep_disabled {
    open my $io, '-|', '/usr/sbin/ioreg', '-r', '-c', 'IOPMrootDomain', '-d', '1' or die "No power registry";
    my $state;
    while (<$io>) { $state = $1 if /"SleepDisabled"\s*=\s*(Yes|No)/; }
    close $io or die "Power registry unavailable";
    die "Unavailable sleep status" unless defined $state;
    return $state eq 'Yes';
}
my $owned = 0;
sub restore {
    return unless $owned;
    for (1..3) {
        if (system('/usr/bin/pmset','-a','disablesleep','0') == 0) {
            $owned = 0;
            return;
        }
        select undef,undef,undef,0.5;
    }
    die "Unable to restore sleep";
}
END { restore() if $owned; }
$SIG{$_} = sub { exit 0 } for qw(TERM HUP INT PIPE QUIT ALRM);
while (1) {
    # When off, block without polling. EOF always ends authorization.
    alarm($owned ? 90 : 0);
    my $count = sysread($channel,my $cmd,1);
    alarm(0);
    last unless $count;
    if ($cmd eq '+') {
        die "Already disabled" if $owned || sleep_disabled();
        $owned = 1;
        system('/usr/bin/pmset','-a','disablesleep','1') == 0 or die "Power request failed";
    } elsif ($cmd eq '-') {
        restore();
    } elsif ($cmd eq '.') {
        next;
    } else {
        last;
    }
    last unless syswrite($channel, $owned ? '1' : '0', 1);
}
