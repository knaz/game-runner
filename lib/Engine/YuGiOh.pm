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
            my ($n1, $n2) = (1, 1);
            "p1 monster zone:\n".join("", map { defined ? "  ".$n1++." $_->{title}\n" : "  ".$n1++." [empty]\n" } @{$s->{p1}{monster_zone}//[]})."\n".
            "p2 monster zone:\n".join("", map { defined ? "  ".$n2++." $_->{title}\n" : "  ".$n2++." [empty]\n" } @{$s->{p2}{monster_zone}//[]});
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
            my $x = $s->{$s->{turn}}{monster_zone}[$which_monster_slot-1];
            $message = "monster zone spot not available", return if defined $s->{$s->{turn}}{monster_zone}[$which_monster_slot-1];
            my $monster = splice @{$s->{$s->{turn}}{hand}}, $which_in_hand-1, 1; # remove from deck
            $s->{$s->{turn}}{monster_zone}[$which_monster_slot-1] = $monster;    # add to field

            push @{$monster->{_log}{$s->{turn_number}}{actions} //= []}, [summoned => {to => $which_monster_slot}];
            push @{$monster->{_log}{$s->{turn_number}}{locations} //= []}, $monster->{_location};

            $monster->{_location} = 'monster zone';
            $monster->{_face_up} = 1;
            $monster->{_atk_or_def} = 'atk';

            my %field_command = $event_types{field}($s);
            $message = $field_command{display}();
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

            my @candidates = all_cards_relevant_to_player($s);

            $s->{_available_effects} = [];

            for my $card (@candidates) {
                EFFECT: for my $effect_key (sort keys %{$card->{effects}}) {
                    my $effect = $card->{effects}{$effect_key};
                    print "$effect_key ($card->{title}) {\n";

                    for my $condition (@{$effect->{conditions}}) {
                        if (evaluate_expression($condition, $card, $effect_key, $s)) {
                            print "    [x] $condition\n";
                        }
                        else {
                            print "} # failed: $condition\n";
                            next EFFECT;
                        }
                    }
                    print "} # passed all conditions!\n";

                    # if we get here: $effect is available
                    push @{$s->{_available_effects}}, { card => $card, effect => $effect_key };
                }
            }
            #print "\n";

            for my $i (0..$#{$s->{_available_effects}}) {
                my $card   = $s->{_available_effects}[$i]{card};
                my $effect = $s->{_available_effects}[$i]{effect};
                my $article =
                    $card->{_location} =~ /extra.*zone/ ? 'the'  :
                    $card->{_owner} eq $s->{turn}       ? 'your' :
                                                          'the opponent\'s' ;
                $display .= ($i+1).". \"$card->{title}\" in $article $card->{_location} can activate: $effect\n";
            }

            return $display;
        },
    },

    activate => sub { my ($s, $c) = @_; my $message;
        permute => sub {
            $message = "must supply two numbers: which effect to activate, position in monster zone, followed by the exact text 'atk' or 'def'", return
                unless $c =~ /\A(\d+) +(\d+) (atk|def)\z/;
            my ($card_and_effect, $which_monster_slot, $atk_def) = ($s->{_available_effects}[$1-1], $2, $3);
            $message = "no available effect #$1", return unless $card_and_effect;
            my $card   = $card_and_effect->{card};
            my $effect = $card_and_effect->{effect};
            if ($card->{effects}{$effect}{what} eq 'this.special_summon') {
                $message = "monster zone spot not available", return if defined $s->{$s->{turn}}{monster_zone}[$which_monster_slot-1];

                push @{$card->{_log}{$s->{turn_number}}{locations} //= []}, $card->{_location};
                push @{$card->{_log}{$s->{turn_number}}{actions} //= []}, [activated => {effect => $effect}];
                push @{$card->{_log}{$s->{turn_number}}{actions} //= []}, [special_summoned => {to => $which_monster_slot}];

                remove_card_from_current_location($s, $card);
                $s->{$s->{turn}}{monster_zone}[$which_monster_slot-1] = $card; # add to field

                $card->{_location} = 'monster zone';
                $card->{_face_up} = 1;
                $card->{_atk_or_def} = $atk_def;
            }
            else {
                die "don't know how to do effect: $card->{effects}{$effect}{what}";
            }
        },
        display => sub { $message },
    },
);

sub remove_card_from_current_location {
    my ($s, $card) = @_;

    if ($card->{_location} eq 'hand') {
        my $player = $card->{_owner};
        my @filtered = grep { $_->{_id} != $card->{_id} } @{$s->{$player}{hand}};
        @{$s->{$player}{hand}} = @filtered;
    }
    else {
        die "do not know how to take a card out of $card->{_location}";
    }
}

sub location_start_of_turn {
    my ($s, $card) = @_;
    return $card->{_location} unless $card->{_log};
    return $card->{_location} unless $card->{_log}{$s->{turn_number}};
    return $card->{_location} unless $card->{_log}{$s->{turn_number}}{locations};
    return $card->{_location} unless @{$card->{_log}{$s->{turn_number}}{locations}};
    return $card->{_log}{$s->{turn_number}}{locations}[0];
}

sub all_cards_relevant_to_player {
    my ($s) = @_;

    grep { defined } (
        @{$s->{$s->{turn}}{hand}},
        @{$s->{$s->{turn}}{deck}},
        @{$s->{$s->{turn}}{gy}},
        @{$s->{$s->{turn}}{monster_zone}},
        @{$s->{$s->{turn}}{field_zone}},
        @{$s->{$s->{turn}}{spell_trap_zone}},

        @{$s->{$s->{not_turn}}{hand}},
        @{$s->{$s->{not_turn}}{deck}},
        @{$s->{$s->{not_turn}}{gy}},
        @{$s->{$s->{not_turn}}{monster_zone}},
        @{$s->{$s->{not_turn}}{field_zone}},
        @{$s->{$s->{not_turn}}{spell_trap_zone}},

        @{$s->{extra_monster_zone}},
    );
}

sub evaluate_expression {
    my ($condition, $card, $effect_key, $s) = @_;

    if ($condition eq 'this_normal_or_special_summoned_this_turn') {
        my $log = $card->{_log}{$s->{turn_number}}{actions} // [];
        my @found = grep { $_->[0] =~ /summoned/ } @$log;
        return @found ? 1 : 0;
    }
    if ($condition eq 'main_phase') {
        return $s->{phase} eq 'mp1' || $s->{phase} eq 'mp2' ? 1 : 0;
    }
    if ($condition eq 'main_phase_2') {
        return $s->{phase} eq 'mp2' ? 1 : 0;
    }
    if ($condition eq 'once_per_turn') {
        my $log = $card->{_log}{$s->{turn_number}}{actions} // [];
        return 0 if grep { $_->[0] eq "effect:$effect_key" } @$log;
        return 1;
    }
    #if ($condition eq 'once_per_turn_this_card_title') {
    #    my $log = $card->{_log}{$s->{turn_number}}{actions} // [];
    #    return 0 if grep { $_->[0] eq "effect:$effect_key" } @$log;
    #    return 1;
    #}

    my @filtered;

    if ($condition =~ s/\Athis(\.|\z)//) {
        @filtered = ($card);
    }
    else {
        @filtered = all_cards_relevant_to_player($s);
    }

    while (1) {
        if ($condition eq '') {
            return @filtered;
        }

        # booleans
        elsif ($condition =~ s/\Aany\?\z//) {
            return @filtered ? 1 : 0;
        }
        elsif ($condition =~ s/\Anone\?\z//) {
            return @filtered ? 0 : 1;
        }
        elsif ($condition =~ s/\Aowners_turn\?\z//) {
            return $filtered[-1]{_owner} eq $s->{turn} ? 1 : 0;
        }
        elsif ($condition =~ s/\Ain_hand\?\z//) {
            return $filtered[-1]{_location} eq 'hand';
        }
        elsif ($condition =~ s/\Ain_gy\?\z//) {
            return $filtered[-1]{_location} eq 'graveyard';
        }
        elsif ($condition =~ s/\Ain_deck\?\z//) {
            return $filtered[-1]{_location} eq 'deck';
        }
        elsif ($condition =~ s/\Aface_up\?\z//) {
            return $filtered[-1]{_face_up} ? 1 : 0;
        }

        # filters (some are analogous to the booleans above)
        elsif ($condition =~ s/\Aface_up(\.|\z)//) {
            @filtered = grep { $_->{_face_up} } @filtered;
        }
        elsif ($condition =~ s/\Amonsters(\.|\z)//) {
            my @missing_type = grep { !defined $_->{type} } @filtered;
            die "These cards are missing a 'type':\n".join('', map "  - $_->{title}\n", @missing_type).$/
                if @missing_type;
            @filtered = grep { $_->{type} eq 'monster' } @filtered;
        }
        elsif ($condition =~ s/\Ai_control(\.|\z)//) {
            @filtered = grep {
                $_->{_location} =~ /\A(monster zone|field zone|spell\/trap zone)\z/
                    &&
                $_->{_owner} eq $s->{turn};
            } @filtered;
        }
        elsif ($condition =~ s/\A(title|species|location_start_of_turn)\((!)?\/(([^\/]|\\\/)*)\/(i)?\)(\.|\z)//) {
            my $field = $1;
            my $not = $2 ? 1 : 0;
            my $i = $5;
            my $pattern = $i ? qr/$3/i : qr/$3/;

            @filtered = grep {
                my $value = $field eq 'location_start_of_turn' ? location_start_of_turn($s, $_) : $_->{$field};
                if ($field eq 'location_start_of_turn') {
                    print "$_->{_id} (($_->{title}))\n    location_start_of_turn: $value\n    location              : $_->{_location}\n";
                }
                $not ? ($value !~ /$pattern/) : ($value =~ /$pattern/);
            } @filtered;
        }
        elsif ($condition =~ s/\A(took_damage|once_per_turn_this_card_title|this_destroyed_monster_in_battle_this_turn|goes_to_gy)(\.|\z)//) {
            print "    TODO: skipping '$1'\n";
            return 0;
        }
        else {
            die "Unknown condition: $condition\n";
        }
    }

    return @filtered ? 1 : 0;

    # hand
    # level(<=4)
    # this_destroyed_monster_in_battle_this_turn
    # this_normal_or_special_summoned_this_turn

    # goes_to_gy
    # once_per_turn(/^Raidraptor/ && /Bloom Vulture$/)
    # once_per_turn(this.name)
}

1;
