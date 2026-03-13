#!/usr/bin/perl

use warnings;
use strict;

use lib "./lib";
use Engine::YuGiOh::Parse;

my $string = q#
effect deck_to_hand {
    can?
}
#;

        #- gy /Fuzzy Lanius/ (turnlog (control))
        #- once(turn card deck_to_hand)
use Data::Dumper;
print Dumper Engine::YuGiOh::Parse::parse($string);
