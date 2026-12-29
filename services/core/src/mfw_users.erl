-module(mfw_users).

-export([find_or_create/2, registered/1, get/1, by_username/1, by_ids/1, set_phone/2, activate/2, set/2, unset/2]).

-define(COLLECTION, <<"users">>).

-spec find_or_create(binary(), binary()) -> map().
find_or_create(Sub, Email) ->
    OnInsert = #{
        <<"_id">> => mfw_session:random_id(),
        <<"email">> => Email,
        <<"roles">> => [<<"reader">>],
        <<"status">> => <<"pending">>,
        <<"createdAt">> => erlang:system_time(second)
    },
    {ok, User} = mfw_db:modify(?COLLECTION, #{<<"googleSub">> => Sub},
        #{<<"$setOnInsert">> => OnInsert}, true),
    User.

-spec registered(binary()) -> boolean().
registered(Sub) ->
    mfw_db:count(?COLLECTION, #{<<"googleSub">> => Sub}) > 0.

-spec get(binary()) -> map() | undefined.
get(Id) ->
    mfw_db:find_one(?COLLECTION, #{<<"_id">> => Id}).

-spec by_username(binary()) -> map() | undefined.
by_username(Username) ->
    mfw_db:find_one(?COLLECTION, #{<<"username">> => Username, <<"status">> => <<"active">>}).

-spec by_ids([binary()]) -> #{binary() => map()}.
by_ids(Ids) ->
    Users = mfw_db:find(?COLLECTION, #{<<"_id">> => #{<<"$in">> => lists:usort(Ids)}}, #{}),
    maps:from_list([{Id, User} || #{<<"_id">> := Id} = User <- Users]).

-spec set_phone(binary(), binary()) -> {ok, map()} | duplicate | not_matched.
set_phone(Id, Phone) ->
    mfw_db:modify(?COLLECTION,
        #{<<"_id">> => Id, <<"phone">> => #{<<"$exists">> => false}},
        #{<<"$set">> => #{<<"phone">> => Phone}}).

-spec activate(binary(), map()) -> {ok, map()} | duplicate | not_matched.
activate(Id, Profile) ->
    mfw_db:modify(?COLLECTION,
        #{<<"_id">> => Id, <<"status">> => <<"pending">>, <<"phone">> => #{<<"$exists">> => true}},
        #{<<"$set">> => searchable(Profile#{<<"status">> => <<"active">>})}).

-spec set(binary(), map()) -> {ok, map()} | duplicate | not_matched.
set(Id, Fields) ->
    mfw_db:modify(?COLLECTION, #{<<"_id">> => Id}, #{<<"$set">> => searchable(Fields)}).

-spec unset(binary(), binary()) -> {ok, map()} | duplicate | not_matched.
unset(Id, Field) ->
    mfw_db:modify(?COLLECTION, #{<<"_id">> => Id}, #{<<"$unset">> => #{Field => <<>>}}).

searchable(#{<<"name">> := Name} = Fields) ->
    Fields#{<<"search">> => mfw_search:normalize(Name)};
searchable(Fields) ->
    Fields.
