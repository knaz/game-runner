package Engine::ODnD;
use warnings;
use strict;

use aliased 'Engine::ODnD::Character';

sub new { bless {}, shift }

our %event_types;
sub event_types { \%event_types }
sub prompt { $_[1]{current_pc} }

%event_types = (
    add_pc => sub { my ($state, $string) = @_;
        compute => sub { },
        permute => sub { my $c = Character->parse($string); $state->{pcs}{$c->name} = $c },
    },

    enter_dungeon => sub { my ($state, $string) = @_;
        compute => sub { "You are in ..." },
        permute => sub { $state->{in_dungeon}++; },
    },

    pc => sub { my ($state, $string) = @_;
        compute => sub { },
        permute => sub { $state->{current_pc} = $string if exists $state->{pcs}{$string}; },
    },

    do => sub { my ($state, $string) = @_;
        compute => sub { "$state->{current_pc} doing this: $string" },
        permute => sub { },
    },

    saving_roll => {
        compute => sub { Die->new('1d6')->roll },
        permute => sub { $_[0]{state}{pcs}{$_[1]{name}}->apply_trap($_[1]{trap}) if $_[2] < 4 },
    },
);

1;
