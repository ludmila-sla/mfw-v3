-module(mfw_ads).

-export([reader/3, search/1]).

-spec reader(binary(), binary(), mfw_auth:session()) -> boolean().
reader(Slug, ChapterId, Session) ->
    Book = mfw_books:visible(Slug, Session),
    Published = [Id || #{<<"_id">> := Id, <<"published">> := _} <- mfw_books:chapters(Book)],
    case lists:splitwith(fun(Id) -> Id =/= ChapterId end, Published) of
        {_, []} ->
            mfw_reply:stop(not_found);
        {Before, _} ->
            not premium(Session)
                andalso maps:get(<<"age">>, Book, undefined) =/= <<"18+">>
                andalso (length(Before) + 1) rem mfw_settings:get(ad_every_chapters) =:= 0
    end.

-spec search(mfw_auth:session()) -> boolean().
search(Session) ->
    not premium(Session) andalso not mfw_age:may_see_adult(Session).

premium(#{user := User}) ->
    mfw_premium:until(User) =/= null;
premium(anonymous) ->
    false.
