-module(mfw_search).

-export([normalize/1, terms/1, filter/2]).

-define(MAX_TERMS, 8).
-define(MAX_AUTHORS, 200).

-spec normalize(unicode:chardata()) -> binary().
normalize(Text) ->
    <<Decomposed/binary>> = unicode:characters_to_nfd_binary(string:lowercase(Text)),
    << <<C/utf8>> || <<C/utf8>> <= Decomposed, C < 16#300 orelse C > 16#36F >>.

-spec terms(binary()) -> [binary()].
terms(Query) ->
    Parts = re:split(normalize(Query), "[^\\p{L}\\p{N}]+", [unicode, ucp, {return, binary}]),
    lists:sublist([Part || Part <- Parts, Part =/= <<>>], ?MAX_TERMS).

-spec filter(binary() | undefined, map()) -> map().
filter(undefined, Base) ->
    Base;
filter(Query, Base) ->
    case terms(Query) of
        [] -> Base;
        Terms -> Base#{<<"$and">> => [matching(Term) || Term <- Terms]}
    end.

matching(Term) ->
    Contains = #{<<"$regex">> => Term},
    Authors = mfw_db:find(<<"users">>,
        #{<<"status">> => <<"active">>,
            <<"$or">> => [#{<<"search">> => Contains}, #{<<"username">> => Contains}]},
        #{projection => #{<<"_id">> => 1}, limit => ?MAX_AUTHORS}),
    #{<<"$or">> => [
        #{<<"search">> => Contains},
        #{<<"authorId">> => #{<<"$in">> => [Id || #{<<"_id">> := Id} <- Authors]}}
    ]}.
