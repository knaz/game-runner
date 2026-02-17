package Engine::ODnD::Character;

our %classes = (
    fighting_man => 1,
    magic_user   => 1,
    cleric       => 1,
);

our %races = (
    man    => 1,
    elf    => 1,
    dwarf  => 1,
    hobbit => 1,
);

our %valid_races_by_class = (
    fighting_man => { man => 1, elf => 1, dwarf => 1, hobbit => 1 },
    magic_user   => { man => 1, elf => 1 },
    cleric       => { man => 1, elf => 1 },
);

sub new {
    my ($pkg, $name, $race, $class, %params) = @_;

    $classes{$class} or die "Unknown character class '$class'";
    $races{$race}    or die "Unknown character race '$race'";

    $valid_races_by_class{$class}{$race} or die "A $race cannot be a $class";

    return bless {
        race  => $race,
        class => $class,
        name  => $name,
        player => $params{player} ? 1 : 0,
    }, $pkg;
}

sub race  { $_[0]{race}  }
sub class { $_[0]{class} }
sub name  { $_[0]{name}  }

sub parse {
    my ($pkg, $string) = @_;

    return $pkg->new($1, $2, $3, player => 1)
        if $string =~ /\A"([\w ]+)" (\w+) (\w+)\z/; # name, race, class

    die "couldn't parse character: $string\n";
}

1;
