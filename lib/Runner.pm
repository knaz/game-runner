package Runner;
use warnings;
use strict;

use YAML;

use Engine::ODnD;
use Engine::YuGiOh;
use State;

sub load {
    my ($pkg, $game_name) = @_;

    -f "./games/$game_name/initial_state" or die "No such game '$game_name'. Create it first";

    my $self = bless {
        loaded_game => $game_name,
    }, $pkg;

    {
        local $State::READONLY = 0;
        $self->{state} = State::recursively_tie(Load do {
            open my $f, "<", "./games/$game_name/initial_state";
            local $/;
            <$f>
        });
    }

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

    if ($handlers{permute}) {
        local $State::READONLY = 0;
        $handlers{permute}($result);
    }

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

1;
