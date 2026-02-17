package Engine::ODnD::Die;

use warnings;
use strict;

sub new {
    my ($pkg, $type) = @_;

    $type = "d100" if $type eq 'percentile';

    $type =~ /\A(\d*)d(\d+)\z/ or die "Unknown die type '$type'";

    return bless {n => $2, rolls => $1 || 1}, $pkg;
}

sub roll {
    my ($self) = @_;
    my $result = 0;
    for my $roll (1..$self->{rolls}) {
        $result += 1 + int rand $self->{n};
    }
    return $result;
}

1;
