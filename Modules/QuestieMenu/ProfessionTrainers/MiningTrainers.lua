local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type Townsfolk
local Townsfolk = QuestieLoader:ImportModule("Townsfolk")
---@type QuestieProfessions
local QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")

---@type NpcId[]
local trainers

if Questie.IsMoP then
    trainers = {
        1384,1681,1701,2222,3001,3137,3175,3357,4254,4598,4999,5392,5513,6297,8128,12035,16663,16752,17488,18747,
        18779,26912,26962,26976,26999,28698,33640,33682,43431,45286,46357,47384,47396,47400,47418,47419,47420,47421,47431,48619,
        50247,52170,52642,57620,65043,65092,66979,67024,
    }
elseif Questie.IsCata then
    trainers = {
        1384,1681,1701,2222,3001,3137,3175,3357,4254,4598,4999,5392,5513,6297,8128,12035,16663,16752,17488,18747,
        18779,26912,26962,26976,26999,28698,33640,33682,43431,45286,46357,47384,47396,47400,47418,47419,47420,47421,47431,48619,
        50247,52170,52642,
    }
elseif Questie.IsWotlk then
    trainers = {
        1681,1701,3001,3137,3175,3357,3555,4254,4598,5392,5513,6297,8128,16663,16752,17488,18747,18779,26912,26962,
        26976,26999,28698,33640,33682,
    }
elseif Questie.IsTBC then
    trainers = {
        1681,1701,3001,3137,3175,3357,3555,4254,4598,5392,5513,6297,8128,16663,16752,17488,18747,18779,
    }
elseif Questie.IsForever then
    trainers = {
        1681,1701,3001,3137,3175,3357,3555,4254,4598,5392,5513,6297,8128,247226,252388,255891,257022,267325,267328,267331,
        267334,267337,
    }
else
    trainers = {
        1681,1701,3001,3137,3175,3357,3555,4254,4598,5392,5513,6297,8128,
    }
end

Townsfolk.SetProfessionTrainerIds(QuestieProfessions.professionKeys.MINING, trainers)
