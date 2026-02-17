#!/usr/bin/perl

use warnings;
use strict;
use lib "./lib";

use Runner;
use Term::ReadLine;

my $runner = Runner->load($ARGV[0]);

print $runner->summary;

$SIG{INT} = sub { $runner->save; exit };

my $term = Term::ReadLine->new('game runner');
my $screen = $term->OUT || \*STDOUT;

while (1) {
    my $prompt = $runner->{engine}->prompt($runner->{state}) // "";

    my $command = $term->readline("$prompt>");

    last unless defined $command;
    next if $command eq "";
    last if $command eq "quit";

    my $result = $runner->do($command);

    print $screen "$result\n" if defined $result;

    $term->addhistory($command) if $command =~ /\S/;
}

$runner->save;
