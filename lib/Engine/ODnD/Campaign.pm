package Engine::ODnD::Campaign;

use warnings;
use strict;

use Map;

sub new {
    my ($pkg, %params) = @_;

    return bless {
        maps => {}, # should have at least 6 for a good campaign
    }, $pkg;
}

sub add_map {
    my ($self, $handle, $name) = @_;

    return $self->{maps}{$handle} = Map->new($name);
}

1;
