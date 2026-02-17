package Runner;
use warnings;
use strict;

use YAML;

sub load {
    my ($pkg, $game_name) = @_;

    -f "./games/$game_name/initial_state" or die "No such game '$game_name'. Create it first";

    my $self = bless {
        loaded_game => $game_name,
    }, $pkg;

    $self->{state} = Load do {
        open my $f, "<", "./games/$game_name/initial_state";
        local $/;
        <$f>
    };

    $self->{engine} = $self->{state}{engine_class}->new($self->{state});

    $self->{log} = !-f "./games/$game_name/log" ? [] : Load do {
        open my $f, "<", "./games/$game_name/log";
        local $/;
        <$f>
    };


    $self->{loaded_context} = "";

    for (@{$self->{log}}) {
        my ($command) = keys %$_;
        my $body = $_->{$command};

        $command .= " $body->{arguments}" if $body->{arguments};

        $self->{loaded_context} .= ($self->{engine}->prompt($self->{state})//'').">$command\n";

        my %new_result = $self->_do($command, $body->{result});

        if ($new_result{display} && $new_result{display} ne ($body->{display} // '')) {
            $self->{loaded_context} .= "!! permuting state with this replay produced different text !!\n";
            $self->{loaded_context} .= "orig: ".($body->{display}//'<undef>')."\n";
            $self->{loaded_context} .= "new : $new_result{display}\n";
        }

        $self->{loaded_context} .= "$body->{display}\n" if $body->{display};
    }

    return $self;
}

sub save {
    my ($self) = @_;

    open my $f, ">", "./games/$self->{loaded_game}/log";
    print $f Dump $self->{log};
}

sub do {
    my ($self, $string) = @_;

    my %done = $self->_do($string);

    delete $done{arguments} if $done{arguments} && $done{arguments} eq '';

    if (!$done{skip_log}) {
        my %entry;

        $entry{arguments} = $done{arguments} if defined $done{arguments} && $done{arguments} ne "";
        $entry{result}    = $done{result}    if defined $done{result};
        $entry{display}   = $done{display}   if defined $done{display};

        push @{$self->{log}}, {$done{command} => \%entry};
    }

    return $done{display};
}

sub _do {
    my ($self, $string, $result) = @_;

    return (skip_log=>1,display=>"No command specified: $string")
        unless $string =~ s/\A(\w+)\b *//;

    my $command = $1;

    return (skip_log=>1,display=>"Unknown command: $command")
        unless ref $self->{engine}->event_types->{$command};

    my %handlers = $self->{engine}->event_types->{$command}($self->{state}, $string);

    $result //= $handlers{compute}() if $handlers{compute};

    $handlers{permute}($result) if $handlers{permute};

    return (
        command   => $command,
        arguments => $string,
        result    => $result,
        display   => ($handlers{display} ? scalar $handlers{display}($result) : $result),
        skip_log  => !exists $handlers{permute},
    );
}

sub summary {
    my ($self) = @_;

    return $self->{loaded_context};
}

package Engine::YuGiOh;
use warnings;
use strict;
use List::Util qw(shuffle);

sub new { bless {}, shift }

our %event_types;
sub event_types { \%event_types }
sub prompt { defined $_[1]{turn} ? "$_[1]{turn} $_[1]{phase}" : "" }

%event_types = (
    start => sub { my ($s, $c) = @_;
        display => sub { }, # optional sub for how to display the compute() result
        compute => sub { { p1 => [ shuffle @{$s->{deck}{player1}{main_deck}} ],
                           p2 => [ shuffle @{$s->{deck}{player2}{main_deck}} ] }; },
        permute => sub {
            my $shuffled_decks = shift;

            my $card_id = 1;

            my %inflated;

            for my $card (
                (map { [p1 => $_] } 0..$#{$shuffled_decks->{p1}}),
                (map { [p2 => $_] } 0..$#{$shuffled_decks->{p2}}),
            ) {
                my ($player, $i) = @$card;
                my $title = $shuffled_decks->{$player}[$i];
                $inflated{$player}[$i] = {
                    title     => $title,
                    _id       => $card_id++,
                    _owner    => $player,
                    _location => 'deck',
                    %{$s->{card_descriptions}{$title}//{}},
                };
            }

            for my $player (qw(p1 p2)) {
                $s->{$player} = {
                    deck => $inflated{$player},
                    hand => [ map { $_->{_location} = 'hand'; $_ } grep {defined} (
                        shift @{$inflated{$player}},
                        shift @{$inflated{$player}},
                        shift @{$inflated{$player}},
                        shift @{$inflated{$player}},
                        shift @{$inflated{$player}},
                    )],
                    monster_zone => [undef, undef, undef, undef, undef],
                    field_zone => [undef],
                    spell_trap_zone => [undef, undef, undef, undef, undef],
                    gy => [],
                };
            }

            $s->{extra_monster_zone} = [undef, undef];

            $s->{turn}        = 'p1';
            $s->{not_turn}    = 'p2';
            $s->{phase}       = 'standby';
            $s->{turn_number} = 1;
        },
    },

    hand => sub { my ($s, $c) = @_;
        display => sub { my $i = 1; join $/, map { "".$i++.". $_->{title}" } @{$s->{$s->{turn}}{hand}//[]} },
    },

    field => sub { my ($s, $c) = @_;
        display => sub {
            "p1 monster zone: ".join(", ", map $_->{title} // '', @{$s->{p1}{monster_zone}//[]})."\n".
            "p2 monster zone: ".join(", ", map $_->{title} // '', @{$s->{p2}{monster_zone}//[]});
        },
    },

    desc => sub { my ($s, $c) = @_;
        display => sub { $s->{$s->{turn}}{hand}[$c-1]{desc} },
    },

    summon => sub { my ($s, $c) = @_; my $message;
        permute => sub {
            $message = "must supply two numbers, position in hand, position in monster zone", return
                unless $c =~ /\A(\d+) +(\d+)\z/;
            my ($which_in_hand, $which_monster_slot) = ($1, $2);
            $message = "not in main phase", return unless $s->{phase} =~ /\A(mp1|mp2)\z/;
            $message = "monster zone spot not available", return if defined $s->{$s->{turn}}{monster_zone}[$which_monster_slot-1];
            $s->{$s->{turn}}{monster_zone}[$which_monster_slot-1] = splice @{$s->{$s->{turn}}{hand}}, $which_in_hand-1, 1;
            push @{$s->{$s->{turn}}{monster_zone}[$which_monster_slot-1]{_log}{$s->{turn_number}} //= []}, [summoned => {to => $which_monster_slot}];
        },
        display => sub { $message },
    },

    next_phase => sub { my ($s, $c) = @_;
        permute => sub {
            return unless defined $s->{phase};
            $s->{phase} = {draw=>'standby',standby=>'mp1',mp1=>'battle',
                           battle=>'mp2',mp2=>'end',end=>'draw'}->{$s->{phase}};
            if ($s->{phase} eq 'draw') { # switch turns:
                my $becoming = $s->{not_turn};
                $s->{not_turn} = $s->{turn};
                $s->{turn} = $becoming;
                $s->{turn_number}++;
            }
        },
    },

    check_effects => sub { my ($s, $c) = @_;
        display => sub {
            my $display = "";

            my @candidates = grep { defined } (
                @{$s->{$s->{turn}}{hand}},
                @{$s->{$s->{turn}}{deck}},
                @{$s->{$s->{turn}}{gy}},
                @{$s->{$s->{turn}}{monster_zone}},
                @{$s->{$s->{turn}}{field_zone}},
                @{$s->{$s->{turn}}{spell_trap_zone}},
                @{$s->{$s->{not_turn}}{monster_zone}},
                @{$s->{extra_monster_zone}},
            );
            print "there are ".scalar(@candidates)." candidates:\n".join("", map "  - $_->{title}: $_->{_owner}'s, in: $_->{_location}\n", @candidates)."\n";

            for my $card (@candidates) {
                EFFECT: for my $effect_key (sort keys %{$card->{effects}}) {
                    my $effect = $card->{effects}{$effect_key};

                    for my $condition (@{$effect->{conditions}}) {
                        next EFFECT unless evaluate_expression($condition, $card, \@candidates);
                    }

                    # if we get here: $effect is available
                    $display .= "A \"$card->{title}\" in $card->{_location} can activate: $effect_key\n";
                }
            }

            return $display;
        },
    },
);

sub evaluate_expression {
    my ($condition, $card, $candidates) = @_;

    my @filtered = @$candidates;

    while (1) {
        if ($condition eq '') {
            return @filtered;
        }
        elsif ($condition =~ s/\Aany\?\z//) {
            print "Are there any that matched? ".(@filtered ? 'yes' : 'no').$/;
            return @filtered ? 1 : 0;
        }
        elsif ($condition =~ s/\Anone\?\z//) {
            print "Are there none that matched? ".(@filtered ? 'no' : 'yes').$/;
            return @filtered ? 0 : 1;
        }
        elsif ($condition =~ s/\Amonsters(\.|\z)//) {
            @filtered = grep {
                my ($location, $card, $info, $id) = @$_;
                $info->{type} eq 'monster';
            } @filtered;
            print "Filtered out non-monsters:\n".join('', map "  - $_->[1]\n", @filtered)."\n";
        }
        elsif ($condition =~ s/\Ai_control(\.|\z)//) {
            @filtered = grep {
                my ($location, $card, $info, $id) = @$_;
                $location =~ /\A(your monster zone|your field zone|your spell\/trap zone)\z/;
            } @filtered;
            print "Filtered out ones I don't control:\n".join('', map "  - $_->[1]\n", @filtered)."\n";
        }
        elsif ($condition =~ s/\A(title|species)\((!)?\/(([^\/]|\\\/)*)\/\)(\.|\z)//) {
            my $field = $1;
            my $not = $2 ? 1 : 0;
            my $pattern = qr/$3/;

            @filtered = grep {
                my ($location, $card, $info, $id) = @$_;
                my $field_value = $field eq 'title' ? $card : $info->{$field};
                $not ? ($field_value !~ /$pattern/) : ($field_value =~ /$pattern/);
            } @filtered;
            print "Filtered out ones ".($not ? "" : "not ")."matching $pattern:\n".join('', map "  - $_->[1]\n", @filtered)."\n";
        }
        elsif ($condition =~ s/\A(your_turn|once_per_turn|main_phase)(\.|\z)//) {
            print "TODO: skipping '$1' check\n";
        }
        else {
            die "Unknown condition: $condition\n";
        }
    }

    # main_phase
    # main_phase_2
    # face_up
    # this_card_in_gy
    # this_card_in_hand
    # hand
    # level(<=4)
    # this_destroyed_monster_in_battle_this_turn
    # this_in_gy_beginning_this_turn
    # this_normal_or_special_summoned_this_turn
    # your_turn

    # goes_to_gy
    # once_per_turn
    # once_per_turn(/^Raidraptor/ && /Bloom Vulture$/)
    # once_per_turn(this.name)

    # species(/.../)
    # title(/.../)
    # title(!/.../)
    # any?
    # monsters
    # i_control
}

1;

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
