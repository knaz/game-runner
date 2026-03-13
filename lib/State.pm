use warnings;
use strict;

package State;

our $READONLY = 1;

sub recursively_tie {
    return $_[0] if !ref $_[0];

    if (ref $_[0] eq 'HASH') {
        my %copy = %{$_[0]};
        tie %{$_[0]}, 'State::Hash';
        for my $key (keys %copy) {
            $_[0]{$key} = recursively_tie($copy{$key});
        }
    }
    elsif (ref $_[0] eq 'ARRAY') {
        my @copy = @{$_[0]};
        tie @{$_[0]}, 'State::Array';
        for my $i (0..$#copy) {
            $_[0][$i] = recursively_tie($copy[$i]);
        }
    }

    return $_[0];
}

package State::Hash; # See /System/Library/Perl/5.34/Tie/Hash.pm
use Tie::Hash;
use base 'Tie::StdHash';

use Carp;

sub STORE {
    croak "Tried to store to state while readonly" if $State::READONLY;
    shift->SUPER::STORE(shift, State::recursively_tie(shift));
}

sub DELETE {
    croak "Tried to delete key from state while readonly" if $State::READONLY;
    shift->SUPER::DELETE(@_);
}

sub CLEAR {
    croak "Tried to clear state while readonly" if $State::READONLY;
    shift->SUPER::CLEAR(@_);
}

sub FETCH {
    print "fetching($_[1])\n";
    $_[0]{$_[1]};
}

package State::Array; # See /System/Library/Perl/5.34/Tie/Array.pm
use Tie::Array;
use base 'Tie::StdArray';

use Carp;

sub STORE {
    croak "Tried to STORE an array in state while readonly" if $State::READONLY;
    shift->SUPER::STORE(shift, State::recursively_tie(shift));
}
sub STORESIZE {
    croak "Tried to STORESIZE an array in state while readonly" if $State::READONLY;
    shift->SUPER::STORESIZE(@_);
}
sub DELETE {
    croak "Tried to DELETE an array in state while readonly" if $State::READONLY;
    shift->SUPER::DELETE(@_);
}
sub CLEAR {
    croak "Tried to CLEAR an array in state while readonly" if $State::READONLY;
    shift->SUPER::CLEAR(@_);
}
sub PUSH {
    croak "Tried to PUSH an array in state while readonly" if $State::READONLY;
    shift->SUPER::PUSH(map { State::recursively_tie($_) } @_);
}
sub POP {
    croak "Tried to POP an array in state while readonly" if $State::READONLY;
    shift->SUPER::POP(@_);
}
sub SHIFT {
    croak "Tried to SHIFT an array in state while readonly" if $State::READONLY;
    shift->SUPER::SHIFT(@_);
}
sub UNSHIFT {
    croak "Tried to UNSHIFT an array in state while readonly" if $State::READONLY;
    shift->SUPER::UNSHIFT(map { State::recursively_tie($_) } @_);
}
sub SPLICE {
    croak "Tried to SPLICE an array in state while readonly" if $State::READONLY;
    shift->SUPER::SPLICE(shift, shift, map { State::recursively_tie($_) } @_);
}

1;
