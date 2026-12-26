use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use Time::HiRes 'sleep';
my $tmp = tempdir('/private/tmp/owl-test-XXXXXXXXXX', CLEANUP=>1);
my $token = tempdir('/private/tmp/owl-XXXXXXXXXX', CLEANUP=>1);
sub write_file {
    my ($file,$text)=@_;
    open my $fh, '>', $file or die $!;
    print $fh $text;
    close $fh;
    chmod 0700,$file;
}
sub read_file {
    open my $fh, '<', shift or return '';
    local $/;
    return <$fh>;
}
my $guard = read_file('Sources/guard.pl');
$guard =~ s{/usr/bin/pmset}{$tmp/pmset}g or die;
$guard =~ s{/usr/sbin/ioreg}{$tmp/ioreg}g or die;
write_file("$tmp/pmset","#!/bin/sh\n[ \"\$3\" = 0 ] && /bin/sleep 0.2\necho \"\$*\" >> $tmp/log\n");
write_file("$tmp/ioreg",qq{#!/bin/sh\necho '"SleepDisabled" = No'\n});
use IO::Socket::UNIX;
$guard =~ s/\$owned \? 90/\$owned ? 1/ or die;
my @command=('/usr/bin/perl','-T','-e',$guard);
my $server=IO::Socket::UNIX->new(Type=>SOCK_STREAM, Local=>"$token/control",Listen=>1) or die $!;
sub log_entries { return read_file("$tmp/log") }
my $cycle="-a disablesleep 1\n-a disablesleep 0\n";
sub launch {
    my $owner=shift;
    my $pid=fork();
    if(!$pid) {exec @command,$owner,$token; die;}
    my $socket=$server->accept or die $!;
    return ($pid,$socket);
}
sub exchange {
    my ($s,$cmd)=@_;
    syswrite($s,$cmd,1) or die $!;
    my $got;
    sysread($s,$got,1);
    return $got;
}
$SIG{ALRM}=sub {die "Test timeout"};
$SIG{PIPE}="IGNORE";
alarm 15;
for my $case ('repeat','signal','hang','crash','invalid','half-close') {
    unlink "$tmp/log";
    my ($pid,$socket)=launch($$);
    is(exchange($socket,'+'),'1',"$case started");
    if($case eq 'repeat') {
        is(exchange($socket,'-'),'0','turned off');
        sleep 1.15;
        is(exchange($socket,'+'),'1','reused connection after idle');
        syswrite($socket,'.',1);
        is(exchange($socket,'-'),'0','turned off again');
        close $socket;
    }
    if($case eq 'signal') {kill 'TERM',$pid;}
    if($case eq 'crash') {close $socket;}
    if($case eq 'invalid') {syswrite($socket,'x',1);}
    if($case eq 'half-close') {shutdown($socket,1);}
    if($case =~ /^(?:signal|hang|invalid|half-close)$/) {
        is(sysread($socket,my $end,1),0,"$case closed the connection");
        is(log_entries(),$cycle,"$case restored sleep before closing");
    }
    waitpid($pid,0);
    is(log_entries(),$case eq 'repeat' ? $cycle.$cycle : $cycle,"$case restored only owned changes");
}
unlink "$tmp/log";
for my $case ('wrong peer','external','cancel') {
    write_file("$tmp/ioreg",qq{#!/bin/sh\necho '"SleepDisabled" = Yes'\n}) if $case eq 'external';
    my ($pid,$socket)=launch($case eq 'wrong peer' ? $$+1 : $$);
    syswrite($socket,'+',1) if $case ne 'cancel';
    close $socket;
    waitpid($pid,0);
    is(log_entries(),'',"$case left sleep settings untouched");
}
alarm 0;
done_testing();
