package Engine::ODnD::Map;

use warnings;
use strict;

sub new {
    my ($pkg, $name) = @_;
    return bless {
        name => $name,
        description => "",
        offset => [0,0,0], # position of this map's 0,0,0 coordinate in the overall world
        npcs => [],
        treasures => [],
        objects => [],
    }, $pkg;
}

1;
