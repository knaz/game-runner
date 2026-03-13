package Engine::YuGiOh::Parse;
use strict;
use warnings;

use Carp;

=head2 parse

    effect deck_to_hand {
        can?
            - gy /Fuzzy Lanius/ (.turnlog control=true)
            - once(turn card deck_to_hand)
    }

=cut

sub parse { local $_ = shift; _parse('top_level') }

sub _parse {
    if ($_[0] eq 'top_level') {
        my %parsed;

        while (length $_ > 0) {
            if (s/\A\s*effect\b//) {
                s/\A\s*(\w+)// or croak "expected alpha numeric effect name after 'effect' keyword";
                my $effect_name = $1;
                s/\A\s*{// or croak "expected '{' after 'effect $effect_name' declaration";
                $parsed{$effect_name} = _parse('effect_body');
                s/\A\s*}// or croak "expected '}' after 'effect $effect_name { [...]'";
            }
            elsif (s/\A\s+//) {
            }
            else {
                croak "can't parse this: $_";
            }
        }

        return \%parsed;
    }

    if ($_[0] eq 'effect_body') {
        my %things;

        while (length $_ > 0) {
            return \%things if /\A}/;

            if (s/\A\s*?([ \t]*)can\?//) {
                $things{can} = _parse('can_criteria', _indentation($1));
            }
            elsif (s/\A\s+//) {
            }
            else {
                croak "can't parse this: $_";
            }
        }

        return \%things;
    }

    if ($_[0] eq 'can_criteria') {
        my @can_criteria;
        my $can_indentation = $_[1];

        s/\A\s*\n//;
        return \@can_criteria unless /\A([ \t]*)/;
        my $indentation = _indentation($1);
        return \@can_criteria unless $indentation >= $can_indentation;

        while (length $_ > 0) {
            #last unless /\A([ \t]+)/ && 
                #    - gy /Fuzzy Lanius/ (turnlog (control))
                #    - once(turn card deck_to_hand)
        }
    }
}

sub _indentation {
    local $_ = shift;
    s/\t/        /g;
    return length $_;
}

1;
