--!strict
-- Russian texts of the first work day (see en_locale_firstday).

return {
    ["tutorial.Patrol.title"] = "Твой первый патруль",
    ["tutorial.Patrol.body"] = "Выпиши {max} штрафа на улице ({count}/{max}). Осторожно – некоторые водители прибегают обратно!",
    ["tutorial.Fixup.title"] = "Приберись в офисе",
    ["tutorial.Fixup.body"] = "Накопи {cost} и удерживай E у ящика с инструментами у двери: {name}.",

    ["assistant.Patrol.1"] = "<b>Вот это</b> вывеска! Мы открыты.",
    ["assistant.Patrol.2"] = "Но офису нужны деньги. Выходи на улицу и выпиши <b>{n} штрафа</b> – стрелка покажет следующую машину.",
    ["assistant.Desk.after_patrol"] = "Отличный патруль, новичок! Ты уже освоился.",
    ["assistant.Fixup.1"] = "Твой первый инспектор! Он будет выписывать штрафы за тебя весь день.",
    ["assistant.Fixup.2"] = "Но здесь всё ещё свалка. Накопи <b>{fixcost}</b> и возьми <b>ящик с инструментами</b> у двери: {name}!",

    ["fixup.Junk"] = "Убрать хлам",
    ["fixup.Wreck"] = "Починить заколоченные окна",
    ["fixup.Wear"] = "Заделать трещины и пятна",
    ["fixup.Grime"] = "Отмыть стены и окна",
    ["fixup.done"] = "{name}: готово!",
    ["fixup.done_sub"] = "Офис дяди уже выглядит лучше.",
    ["prompt.fixup"] = "{name}",
    ["goal.fixup"] = "Офис: {name}",
}
