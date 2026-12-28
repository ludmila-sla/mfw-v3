-module(mfw_error).

-export([response/2]).

-export_type([code/0]).

-type code() ::
    validation_failed | unauthenticated | forbidden | not_found | conflict | rate_limited | internal.

-spec response(code(), binary()) -> {cowboy:http_status(), map()}.
response(Code, RequestId) ->
    {Status, Message} = describe(Code),
    {Status, #{code => Code, message => Message, requestId => RequestId}}.

describe(validation_failed) -> {400, <<"Requisição inválida"/utf8>>};
describe(unauthenticated) -> {401, <<"Autenticação necessária"/utf8>>};
describe(forbidden) -> {403, <<"Acesso negado"/utf8>>};
describe(not_found) -> {404, <<"Não encontrado"/utf8>>};
describe(conflict) -> {409, <<"Conflito com o estado atual"/utf8>>};
describe(rate_limited) -> {429, <<"Muitas requisições"/utf8>>};
describe(internal) -> {500, <<"Erro interno"/utf8>>}.
