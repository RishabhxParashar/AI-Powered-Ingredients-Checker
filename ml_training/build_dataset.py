"""Builds an expanded, deduplicated 1,500+ Food & Cosmetic ingredient dataset.

Combines curated real-world Food additives, E/INS codes, whole foods, vitamins,
minerals, spices, botanical extracts, INCI skincare actives, emulsifiers,
preservatives, surfactants, UV filters, dyes, and restricted chemicals.

Strictly writes inside `d:\\DevRDP\\My First App\\ml_training\\ingredient_dataset.csv`.
"""

from __future__ import annotations

import csv
from collections import Counter
from pathlib import Path

OUT_PATH = Path(__file__).resolve().parent / "ingredient_dataset.csv"


def expand_variants(items: list[str]) -> list[str]:
    return [item.strip().lower() for item in items if item.strip()]


# ---------------------------------------------------------------------------
# FOOD: GOOD
# ---------------------------------------------------------------------------
FOOD_GOOD_CORE = [
    # Grains & Pseudo-grains
    "whole oats", "rolled oats", "steel cut oats", "oat bran", "oat beta glucan",
    "whole oat flour", "sprouted oat flour", "whole wheat flour", "whole grain wheat",
    "whole durum wheat", "whole grain brown rice", "brown rice flour", "wild rice",
    "black rice", "red rice", "quinoa", "quinoa flour", "red quinoa", "white quinoa",
    "amaranth grain", "amaranth flour", "millet flour", "pearl millet", "finger millet",
    "foxtail millet", "barnyard millet", "sorghum flour", "jowar flour", "bajra flour",
    "ragi flour", "buckwheat flour", "groats buckwheat", "hulled barley", "barley grain",
    "whole rye", "rye flour", "spelt flour", "kamut wheat", "farro grain", "teff flour",
    "freekeh grain", "bulgur wheat", "whole cornmeal", "stone ground cornmeal",
    # Legumes & Plant Proteins
    "chickpeas", "chickpea flour", "roasted chickpeas", "garbanzo beans",
    "red lentils", "green lentils", "black lentils", "yellow lentils", "lentil flour",
    "lentil protein", "moong dal", "green gram", "black gram", "urad dal", "toor dal",
    "black beans", "kidney beans", "pinto beans", "navy beans", "cannellini beans",
    "adzuki beans", "mung beans", "edamame", "tempeh", "tofu", "pea protein",
    "pea protein isolate", "organic pea protein", "fava bean protein", "hemp protein",
    "pumpkin seed protein", "brown rice protein", "almond protein",
    # Dairy & Fermented Proteins
    "whey protein isolate", "whey protein concentrate", "hydrolyzed whey protein",
    "micellar casein", "greek yogurt", "plain yogurt", "skyr yogurt", "kefir",
    "kefir cultures", "buttermilk", "cottage cheese", "paneer", "whole milk",
    "a2 whole milk", "egg whites", "whole egg", "free range egg", "pasteurized egg yolk",
    "live active cultures", "live probiotic cultures", "lactobacillus acidophilus",
    "lactobacillus rhamnosus", "lactobacillus casei", "lactobacillus plantarum",
    "lactobacillus reuteri", "bifidobacterium lactis", "bifidobacterium longum",
    "bifidobacterium breve", "saccharomyces boulardii", "bacillus coagulans",
    # Nuts & Seeds
    "almonds", "raw almonds", "roasted almonds", "blanched almonds", "almond butter",
    "walnuts", "raw walnuts", "walnut butter", "hazelnuts", "filberts", "pecans",
    "macadamia nuts", "cashew nuts", "raw cashews", "cashew butter", "pistachios",
    "brazil nuts", "pine nuts", "chestnuts", "peanuts raw", "roasted peanuts",
    "natural peanut butter", "pumpkin seeds", "pepitas", "sunflower seeds",
    "chia seeds", "black chia seeds", "white chia seeds", "flaxseed", "flaxseed meal",
    "golden flaxseed", "ground linseed", "hemp hearts", "hemp seeds", "sesame seeds",
    "black sesame seeds", "tahini", "poppy seeds", "watermelon seeds", "melons seeds",
    "basil seeds", "sabja seeds", "fenugreek seeds",
    # Healthy Oils & Fats
    "extra virgin olive oil", "cold pressed olive oil", "virgin olive oil",
    "avocado oil", "cold pressed avocado oil", "walnut oil", "flaxseed oil",
    "hemp seed oil", "sesame oil", "cold pressed sesame oil", "extra virgin coconut oil",
    "mustard oil cold pressed", "macadamia nut oil", "almond oil edible",
    "chia seed oil", "mct oil", "omega 3 fish oil", "algae omega 3 oil", "dha algal oil",
    "epa dha oil", "ghee grass fed",
    # Fruits & Berries
    "apple puree", "dried apple", "apple fiber", "banana puree", "green banana flour",
    "pear puree", "peach puree", "mango puree", "papaya puree", "guava puree",
    "pineapple juice", "orange juice", "lemon juice", "lime juice", "grapefruit extract",
    "pomegranate juice", "pomegranate arils", "blueberry powder", "wild blueberry",
    "strawberry powder", "raspberry powder", "blackberry puree", "cranberry dried",
    "acai berry powder", "maqui berry powder", "elderberry extract", "acerola cherry",
    "amla powder", "indian gooseberry", "goji berries", "mulberries", "dates",
    "medjool dates", "date paste", "figs dried", "prunes", "raisins", "apricots dried",
    "kiwi puree", "passion fruit puree", "coconut water", "unsweetened coconut flakes",
    # Vegetables & Greens
    "spinach powder", "kale leaf powder", "broccoli powder", "cauliflower flour",
    "beetroot powder", "beetroot juice", "carrot puree", "carrot juice concentrate",
    "sweet potato flour", "sweet potato puree", "pumpkin puree", "butternut squash",
    "tomato paste", "sun dried tomatoes", "bell pepper powder", "red cabbage extract",
    "moringa leaf powder", "wheatgrass powder", "barley grass powder", "spirulina",
    "chlorella", "seaweed extract", "nori flakes", "wakame", "kelp powder", "kombu",
    "green peas", "zucchini puree", "celery powder natural", "parsley flakes",
    "coriander leaves", "cilantro", "mint leaves", "basil leaf", "oregano", "thyme",
    "rosemary", "sage leaf", "dill weed", "chives",
    # Spices, Herbs & Botanicals
    "turmeric", "turmeric extract", "curcumin", "ginger root", "dried ginger",
    "cinnamon powder", "ceylon cinnamon", "cardamom powder", "cardamom extract",
    "clove powder", "nutmeg", "mace spice", "garlic powder", "roasted garlic",
    "onion powder", "shallot powder", "black pepper", "black pepper extract",
    "piperine", "white pepper", "cayenne pepper", "paprika powder", "smoked paprika",
    "cumin seeds", "coriander seeds", "fennel seeds", "caraway seeds", "anise seed",
    "star anise", "saffron extract", "mustard seeds", "curry leaves", "lemongrass",
    "ashwagandha root extract", "tulsi extract", "holy basil", "brahmi extract",
    "shatavari extract", "ginseng root extract", "hibiscus flower", "chamomile flower",
    "green tea extract", "matcha powder", "oolong tea extract", "cocoa nibs",
    "raw cacao powder", "unsweetened cocoa powder", "vanilla bean extract",
    # Fibers & Prebiotics
    "inulin", "chicory root fiber", "fructooligosaccharides", "galactooligosaccharides",
    "psyllium husk", "acacia fiber", "oat fiber", "apple pectin", "citrus pectin",
    "resistant starch", "resistant dextrin", "prebiotic fiber", "bamboo fiber",
    "konjac glucomannan", "beta glucan",
    # Vitamins, Minerals & Amino Acids
    "vitamin a palmitate food", "beta carotene", "vitamin b1 thiamine", "thiamine mononitrate",
    "vitamin b2 riboflavin", "vitamin b3 niacin", "vitamin b5 pantothenic acid",
    "vitamin b6 pyridoxine", "vitamin b7 biotin", "vitamin b9 folate", "methylfolate",
    "vitamin b12", "methylcobalamin", "vitamin c", "ascorbic acid", "vitamin d2",
    "vitamin d3", "cholecalciferol", "vitamin e", "d alpha tocopherol", "vitamin k2",
    "calcium carbonate", "calcium citrate", "magnesium citrate", "magnesium glycinate",
    "magnesium oxide food", "zinc gluconate", "zinc citrate", "zinc bisglycinate",
    "iron fumarate", "ferrous bisglycinate", "selenium yeast", "selenomethionine",
    "potassium citrate", "potassium chloride", "iodine kelp", "copper gluconate",
    "manganese sulfate food", "chromium picolinate", "l glutamine", "l leucine",
    "l isoleucine", "l valine", "l arginine", "l lysine", "taurine", "l theanine",
    "l carnitine", "creatine monohydrate", "collagen peptides", "electrolyte blend",
    # Safe Base & Natural Extracts
    "filtered water", "purified water", "spring water", "mineral water", "rosemary extract",
    "mixed tocopherols", "natural antioxidant extract", "green tea polyphenols",
    "turmeric oleoresin", "spirulina blue extract", "hibiscus extract",
    "e100", "ins 100", "e140", "ins 140", "e160a", "ins 160a", "e162", "ins 162",
    "e163", "ins 163", "e300", "ins 300", "e306", "ins 306", "e307", "ins 307",
    "e392", "ins 392", "e440", "ins 440",
]

# ---------------------------------------------------------------------------
# FOOD: MODERATE
# ---------------------------------------------------------------------------
FOOD_MODERATE_CORE = [
    # Acids & Acidity Regulators
    "citric acid", "e330", "ins 330", "malic acid", "e296", "ins 296",
    "lactic acid", "e270", "ins 270", "tartaric acid", "e334", "ins 334",
    "fumaric acid", "e297", "ins 297", "acetic acid", "e260", "ins 260",
    "phosphoric acid", "e338", "ins 338", "sodium citrate", "e331", "ins 331",
    "calcium citrate acidity", "sodium acetate", "e262", "ins 262", "potassium tartrate",
    "cream of tartar", "e336", "ins 336", "glucono delta lactone", "e575", "ins 575",
    # Refined Flours & Starches
    "refined wheat flour", "enriched wheat flour", "bleached wheat flour", "all purpose flour",
    "white flour", "maida", "white rice flour", "glutinous rice flour", "corn starch",
    "maize starch", "potato starch", "tapioca starch", "cassava starch", "arrowroot starch",
    "wheat starch", "modified food starch", "modified corn starch", "modified tapioca starch",
    "modified potato starch", "modified wheat starch", "acetylated starch", "maltodextrin",
    "corn maltodextrin", "wheat maltodextrin", "tapioca maltodextrin", "dextrin",
    "pregelatinized starch", "e1412", "ins 1412", "e1422", "ins 1422", "e1442", "ins 1442",
    "e1404", "ins 1404", "e1414", "ins 1414", "e1450", "ins 1450",
    # Sugars, Syrups & Polyols
    "sugar", "cane sugar", "white sugar", "brown sugar", "raw sugar", "refined sugar",
    "icing sugar", "powdered sugar", "sucrose", "dextrose", "anhydrous dextrose",
    "glucose", "glucose syrup", "liquid glucose", "corn syrup solids", "invert sugar",
    "invert sugar syrup", "golden syrup", "molasses", "caramelized sugar", "barley malt extract",
    "malt syrup", "rice syrup", "brown rice syrup", "agave nectar", "agave syrup",
    "maple syrup", "honey", "honey powder", "jaggery", "jaggery powder", "coconut sugar",
    "palm sugar", "date syrup", "fructose", "crystalline fructose", "maltose", "lactose",
    "trehalose", "galactose", "turbinado sugar", "demerara sugar", "muscovado sugar",
    "sorbitol", "e420", "ins 420", "mannitol", "e421", "ins 421", "xylitol", "e967", "ins 967",
    "maltitol", "e965", "ins 965", "erythritol", "e968", "ins 968", "isomalt", "e953", "ins 953",
    "lactitol", "e966", "ins 966", "polyglycitol syrup", "allulose",
    # Non-Nutritive Sweeteners (Moderate)
    "sucralose", "e955", "ins 955", "acesulfame potassium", "ace k", "e950", "ins 950",
    "stevia leaf extract", "steviol glycosides", "e960", "ins 960", "reb a",
    "monk fruit extract", "mogrosides", "thaumatin", "e957", "ins 957",
    # Salt & Sodium Compounds
    "salt", "table salt", "iodized salt", "sea salt", "rock salt", "pink himalayan salt",
    "black salt", "sodium chloride", "low sodium salt", "sodium bicarbonate", "baking soda",
    "e500", "ins 500", "baking powder", "ammonium bicarbonate", "e503", "ins 503",
    "sodium acid pyrophosphate", "e450", "ins 450", "disodium phosphate", "e339", "ins 339",
    "trisodium phosphate", "tetrasodium pyrophosphate", "sodium hexametaphosphate",
    "e452", "ins 452", "tricalcium phosphate", "e341", "ins 341", "dipotassium phosphate",
    "e340", "ins 340", "sodium tripolyphosphate", "calcium chloride", "e509", "ins 509",
    "calcium sulfate", "e516", "ins 516", "magnesium carbonate", "e504", "ins 504",
    "silicon dioxide anticaking", "e551", "ins 551", "sodium aluminosilicate",
    # Emulsifiers & Stabilizers
    "soy lecithin", "sunflower lecithin", "lecithin", "rapeseed lecithin", "e322", "ins 322",
    "mono and diglycerides", "mono and diglycerides of fatty acids", "e471", "ins 471",
    "diacetyl tartaric acid esters", "datem", "e472e", "ins 472e", "e472b", "ins 472b",
    "sodium stearoyl lactylate", "e481", "ins 481", "calcium stearoyl lactylate",
    "e482", "ins 482", "polyglycerol polyricinoleate", "pgpr", "e476", "ins 476",
    "sorbitan monostearate", "e491", "ins 491", "sorbitan tristearate", "e492", "ins 492",
    "sucrose esters of fatty acids", "e473", "ins 473", "propylene glycol esters",
    "e477", "ins 477", "polysorbate 60 food", "e435", "ins 435", "polydextrose",
    "e1200", "ins 1200", "microcrystalline cellulose", "e460", "ins 460",
    "hydroxypropyl methylcellulose", "hpmc", "e464", "ins 464", "methylcellulose",
    "e461", "ins 461", "glycerol", "glycerin food grade", "e422", "ins 422",
    "propylene glycol food", "e1520", "ins 1520",
    # Gums & Thickeners
    "xanthan gum", "e415", "ins 415", "guar gum", "e412", "ins 412",
    "locust bean gum", "carob bean gum", "e410", "ins 410", "gum arabic",
    "acacia gum", "e414", "ins 414", "gellan gum", "e418", "ins 418",
    "tara gum", "e417", "ins 417", "karaya gum", "e416", "ins 416",
    "tragacanth gum", "e413", "ins 413", "sodium alginate", "e401", "ins 401",
    "calcium alginate", "e404", "ins 404", "agar agar", "e406", "ins 406",
    "gelatin", "bovine gelatin", "fish gelatin",
    # Milder Preservatives
    "potassium sorbate", "e202", "ins 202", "sorbic acid", "e200", "ins 200",
    "calcium sorbate", "e203", "ins 203", "calcium propionate", "e282", "ins 282",
    "sodium propionate", "e281", "ins 281", "propionic acid", "e280", "ins 280",
    "nisin", "e234", "ins 234", "natamycin", "e235", "ins 235",
    "sodium erythorbate", "e316", "ins 316", "ascorbyl palmitate", "e304", "ins 304",
    # Refined Oils, Processed Proteins & Flavors
    "sunflower oil", "refined sunflower oil", "high oleic sunflower oil", "soybean oil",
    "refined soybean oil", "canola oil", "rapeseed oil", "corn oil", "refined corn oil",
    "rice bran oil", "cottonseed oil", "safflower oil", "peanut oil refined",
    "refined coconut oil", "fractionated coconut oil", "cocoa butter substitute",
    "cocoa butter equivalent", "butterfat", "milk fat", "anhydrous milk fat",
    "skimmed milk powder", "nonfat dry milk", "whole milk powder", "whey powder",
    "whey permeate", "demineralized whey", "milk solids", "caseinate", "sodium caseinate",
    "calcium caseinate", "soy protein isolate", "soy protein concentrate",
    "texturized vegetable protein", "tvp", "hydrolyzed soy protein", "vital wheat gluten",
    "yeast extract", "autolyzed yeast extract", "inactive yeast", "nutritional yeast",
    "natural flavors", "natural flavoring", "natural flavour", "natural vanilla flavor",
    "natural smoke flavor", "spice extractives", "natural identical flavor",
    "annatto extract", "e160b", "ins 160b", "paprika oleoresin", "e160c", "ins 160c",
    "caramel color", "caramel colour", "e150a", "ins 150a", "e150c", "ins 150c",
    "e150d", "ins 150d", "cochineal carmine", "e120", "ins 120", "caffeine anhydrous",
    "guarana extract", "taurine energy", "glazing agent beeswax", "e901", "ins 901",
    "carnauba wax", "e903", "ins 903", "shellac glazing", "e904", "ins 904",
]

# ---------------------------------------------------------------------------
# FOOD: BAD
# ---------------------------------------------------------------------------
FOOD_BAD_CORE = [
    # Trans Fats & Palm/Hydrogenated Oils
    "palm oil", "refined palm oil", "palmolein", "palmolein oil", "refined palmolein",
    "palm kernel oil", "fractionated palm oil", "palm stearin", "palm olein fraction",
    "edible vegetable oil palm", "vegetable oil palm", "interesterified palm oil",
    "partially hydrogenated oil", "partially hydrogenated soybean oil",
    "partially hydrogenated palm oil", "partially hydrogenated vegetable oil",
    "partially hydrogenated cottonseed oil", "hydrogenated vegetable oil",
    "hydrogenated palm oil", "hydrogenated palm kernel oil", "hydrogenated fat",
    "fully hydrogenated shortening", "vanaspati", "vanaspati ghee", "bakery shortening",
    "industrial shortening", "margarine hydrogenated", "artificial trans fat",
    "trans fatty acids", "brominated vegetable oil", "bvo", "e443", "ins 443",
    # High-Risk Sugars
    "high fructose corn syrup", "hfcs", "hfcs 42", "hfcs 55", "glucose fructose syrup",
    "fructose glucose syrup", "high fructose syrup", "isoglucose", "liquid fructose syrup",
    # Harsh Preservatives & Sulfites
    "sodium benzoate", "e211", "ins 211", "benzoate of soda", "potassium benzoate",
    "e212", "ins 212", "calcium benzoate", "e213", "ins 213", "benzoic acid",
    "e210", "ins 210", "ethyl paraben food", "e214", "ins 214", "propyl paraben food",
    "e216", "ins 216", "methyl paraben food", "e218", "ins 218",
    "sodium nitrite", "e250", "ins 250", "sodium nitrate", "e251", "ins 251",
    "potassium nitrate", "e252", "ins 252", "potassium nitrite", "e249", "ins 249",
    "sodium metabisulfite", "e223", "ins 223", "potassium metabisulfite", "e224", "ins 224",
    "sodium sulfite", "e221", "ins 221", "sodium bisulfite", "e222", "ins 222",
    "sulfur dioxide", "sulphur dioxide", "e220", "ins 220", "calcium sulfite",
    "e226", "ins 226", "calcium bisulfite", "e227", "ins 227", "potassium bisulfite",
    "e228", "ins 228", "hexamine", "e239", "ins 239", "boric acid food", "e284", "ins 284",
    "sodium tetraborate", "e285", "ins 285", "biphenyl", "e230", "ins 230",
    "orthophenyl phenol", "e231", "ins 231",
    # Synthetic Antioxidants
    "tbhq", "tertiary butylhydroquinone", "e319", "ins 319",
    "bha", "butylated hydroxyanisole", "e320", "ins 320",
    "bht", "butylated hydroxytoluene", "e321", "ins 321",
    "propyl gallate", "e310", "ins 310", "octyl gallate", "e311", "ins 311",
    "dodecyl gallate", "e312", "ins 312", "ethoxyquin",
    # Synthetic Dyes & Azo Colors
    "tartrazine", "yellow 5", "fd&c yellow 5", "e102", "ins 102", "yellow 5 lake",
    "quinoline yellow", "e104", "ins 104", "sunset yellow", "sunset yellow fcf",
    "yellow 6", "fd&c yellow 6", "e110", "ins 110", "yellow 6 lake",
    "azocarmoisine", "carmoisine", "azorubine", "e122", "ins 122",
    "amaranth dye", "e123", "ins 123", "ponceau 4r", "cochineal red a", "e124", "ins 124",
    "erythrosine", "red 3", "fd&c red 3", "e127", "ins 127",
    "red 2g", "e128", "ins 128", "allura red", "allura red ac", "red 40", "fd&c red 40",
    "e129", "ins 129", "red 40 lake", "patent blue v", "e131", "ins 131",
    "indigo carmine", "indigotine", "blue 2", "fd&c blue 2", "e132", "ins 132",
    "brilliant blue", "brilliant blue fcf", "blue 1", "fd&c blue 1", "e133", "ins 133",
    "blue 1 lake", "green s", "e142", "ins 142", "fast green fcf", "green 3", "e143", "ins 143",
    "brilliant black bn", "e151", "ins 151", "brown ht", "e155", "ins 155",
    "lithol rubine bk", "e180", "ins 180", "artificial food color", "synthetic dye",
    "artificial color yellow", "artificial color red", "artificial color blue",
    "titanium dioxide food grade", "e171", "ins 171", "aluminum lake pigment",
    # Flavor Enhancers & Artificial Flavors
    "monosodium glutamate", "msg", "e621", "ins 621", "flavour enhancer 621",
    "flavor enhancer 621", "monopotassium glutamate", "e622", "ins 622",
    "calcium diglutamate", "e623", "ins 623", "monoammonium glutamate", "e624", "ins 624",
    "disodium guanylate", "e627", "ins 627", "flavor enhancer 627",
    "disodium inosinate", "e631", "ins 631", "flavor enhancer 631",
    "disodium ribonucleotides", "e635", "ins 635", "flavor enhancer 635",
    "artificial flavors", "artificial flavour", "artificial flavoring",
    "synthetic flavoring", "artificial butter flavor", "diacetyl",
    "nature identical flavouring", "ethyl vanillin synthetic", "artificial smoke flavoring",
    # High-Risk Artificial Sweeteners
    "aspartame", "e951", "ins 951", "neotame", "e961", "ins 961",
    "advantame", "e969", "ins 969", "saccharin", "sodium saccharin", "e954", "ins 954",
    "cyclamate", "sodium cyclamate", "calcium cyclamate", "e952", "ins 952",
    "salt of aspartame acesulfame", "e962", "ins 962",
    # Banned / Ultra-Processed Dough & Texture Additives
    "potassium bromate", "e924", "ins 924", "bromated flour", "calcium bromate",
    "azodicarbonamide", "ada", "e927a", "ins 927a", "chlorine dioxide flour",
    "benzoyl peroxide flour", "calcium peroxide", "e930", "ins 930",
    "carrageenan", "e407", "ins 407", "processed eucheuma seaweed", "e407a", "ins 407a",
    "polysorbate 80", "tween 80", "e433", "ins 433", "polysorbate 20 food", "e432", "ins 432",
    "carboxymethyl cellulose", "sodium carboxymethylcellulose", "cmc", "e466", "ins 466",
    "sodium aluminum phosphate", "e541", "ins 541", "sodium aluminum sulfate", "e521", "ins 521",
    "aluminum sulfate", "e520", "ins 520", "potassium aluminum silicate", "e555", "ins 555",
    "sodium ferrocyanide", "e535", "ins 535", "potassium ferrocyanide", "e536", "ins 536",
    "ammonium caramel", "sulfite ammonia caramel", "olestra", "propylene oxide residue",
    "methylene chloride trace", "artificial clouding agent", "mineral oil food grade",
    "e905a", "ins 905a", "castor oil refined additive", "stearyl tartrate", "e483",
    "polyoxyethylene stearate", "e431", "ins 431", "sucroglycerides", "e474",
    "ammonium phosphatides", "e442", "sodium stearoyl", "synthetic sweetener blend",
    "deep fried palm oil", "reheated vegetable oil", "refined bleached deodorized palm",
    "hydrogenated coconut shortening", "partially hydrogenated canola oil",
    "partially hydrogenated peanut oil", "refined cottonseed shortening",
    "artificial creamer solids", "non dairy creamer hydrogenated",
]

# ---------------------------------------------------------------------------
# COSMETIC: GOOD
# ---------------------------------------------------------------------------
COSMETIC_GOOD_CORE = [
    # Humectants & Barrier Repair
    "niacinamide", "nicotinamide", "vitamin b3", "hyaluronic acid", "sodium hyaluronate",
    "hydrolyzed hyaluronic acid", "sodium acetylated hyaluronate", "hyaluronic acid crosspolymer",
    "polyglutamic acid", "glycerin", "vegetable glycerin", "glycerol", "panthenol",
    "d panthenol", "dexpanthenol", "pro vitamin b5", "pantothenic acid",
    "ceramide np", "ceramide ap", "ceramide eop", "ceramide ng", "ceramide ns",
    "ceramide eos", "ceramides complex", "phytosphingosine", "sphingolipids",
    "cholesterol", "skin lipids", "squalane", "plant squalane", "olive squalane",
    "sugarcane squalane", "hemisqualane", "sodium pca", "pca", "betaine",
    "trehalose", "ectoin", "saccharide isomerate", "beta glucan", "oat beta glucan",
    "mushroom beta glucan", "tremella fuciformis extract", "snow mushroom extract",
    "pullulan", "xylitylglucoside", "anhydroxylitol", "mannose", "fructose humectant",
    "honey extract", "propolis extract", "royal jelly extract", "snail secretion filtrate",
    "urea gentle", "allantoin", "glyoxyldiureide",
    # Soothing & Calming Botanicals
    "centella asiatica", "centella asiatica extract", "cica extract", "madecassoside",
    "asiaticoside", "madecassic acid", "asiatic acid", "colloidal oatmeal",
    "avena sativa kernel flour", "avena sativa kernel extract", "oat kernel oil",
    "aloe barbadensis leaf juice", "aloe vera extract", "chamomilla recutita extract",
    "chamomile flower extract", "bisabolol", "alpha bisabolol", "calendula officinalis extract",
    "calendula flower extract", "green tea leaf extract", "camellia sinensis leaf extract",
    "white tea extract", "matcha extract", "licorice root extract",
    "glycyrrhiza glabra root extract", "dipotassium glycyrrhizate", "glabridin",
    "mugwort extract", "artemisia princeps extract", "heartleaf extract",
    "houttuynia cordata extract", "cucumber fruit extract", "cucumis sativus extract",
    "oat amino acids", "rose water", "rosa damascena flower water", "thermal spring water",
    "rice ferment filtrate", "sake filtrate", "galactomyces ferment filtrate",
    "bifida ferment lysate", "lactobacillus ferment", "saccharomyces ferment",
    "panax ginseng root extract", "ginsenoside", "willow bark extract",
    "arnica montana extract", "comfrey root extract", "symphytum officinale",
    "blue tansy extract", "sea buckthorn extract", "hippophae rhamnoides oil",
    "pomegranate sterols", "cranberry seed oil", "blueberry seed oil", "raspberry seed oil",
    # Antioxidants & Brightening Actives
    "tocopherol", "alpha tocopherol", "tocopheryl acetate", "vitamin e",
    "sodium ascorbyl phosphate", "magnesium ascorbyl phosphate", "ethyl ascorbic acid",
    "3 o ethyl ascorbic acid", "ascorbyl glucoside", "ascorbyl tetraisopalmitate",
    "tetrahexyldecyl ascorbate", "l ascorbic acid stabilized", "ferulic acid",
    "resveratrol", "coenzyme q10", "ubiquinone", "astaxanthin", "lycopene",
    "glutathione", "alpha arbutin", "arbutin", "kojic acid dipalmitate",
    "tranexamic acid", "azelaic acid", "potassium azeloyl diglycinate", "carnosine",
    "ergothioneine", "superoxide dismutase", "pycnogenol", "caffeine topical",
    "adenosine", "turmeric extract topical", "curcuminoids",
    # Gentle Exfoliants & Anti-Aging Actives
    "salicylic acid", "beta hydroxy acid", "betaine salicylate", "capryloyl salicylic acid",
    "mandelic acid", "lactobionic acid", "gluconolactone", "polyhydroxy acid",
    "lactic acid gentle", "papain enzyme", "bromelain enzyme", "rice bran enzyme",
    "retinol", "encapsulated retinol", "retinaldehyde", "retinal", "hydroxypinacolone retinoate",
    "granactive retinoid", "bakuchiol",
    # Peptides & Amino Acids
    "copper tripeptide 1", "ghk cu", "palmitoyl pentapeptide 4", "matrixyl",
    "palmitoyl tripeptide 1", "palmitoyl tetrapeptide 7", "palmitoyl tripeptide 38",
    "acetyl hexapeptide 8", "argireline", "acetyl octapeptide 3", "nonapeptide 1",
    "sh oligopeptide 1", "hexapeptide 2", "tripeptide 29", "carnosine peptide",
    "arginine", "serine", "glycine", "alanine", "proline", "valine", "threonine",
    "histidine", "phenylalanine", "aspartic acid", "glutamic acid", "lysine",
    "hydrolyzed silk protein", "hydrolyzed rice protein", "hydrolyzed quinoa protein",
    "hydrolyzed oat protein", "hydrolyzed keratin", "hydrolyzed collagen",
    # Nourishing Plant Oils & Butters
    "shea butter", "butyrospermum parkii butter", "cocoa seed butter",
    "theobroma cacao seed butter", "mango seed butter", "mangifera indica seed butter",
    "murumuru butter", "cupuacu butter", "kokum butter", "jojoba seed oil",
    "simmondsia chinensis seed oil", "rosehip seed oil", "rosa canina fruit oil",
    "argan oil", "argania spinosa kernel oil", "marula oil", "sclerocarya birrea seed oil",
    "sweet almond oil", "prunus amygdalus dulcis oil", "avocado oil cosmetic",
    "meadowfoam seed oil", "limnanthes alba seed oil", "camellia japonica seed oil",
    "tsubaki oil", "evening primrose oil", "borage seed oil", "hemp seed oil cosmetic",
    "flaxseed oil cosmetic", "grapeseed oil", "sunflower seed oil cosmetic",
    "olive fruit oil", "sesame seed oil cosmetic", "macadamia integrifolia seed oil",
    "baobab seed oil", "tamanu oil", "moringa seed oil", "prickly pear seed oil",
    "safflower seed oil", "rice bran oil cosmetic", "castor seed oil",
    "abyssinian seed oil", "kukui nut oil", "passionfruit seed oil",
    # Mineral UV Filters, Clays & Gentle Bases
    "zinc oxide", "non nano zinc oxide", "ci 77947", "titanium dioxide mineral",
    "ci 77891", "iron oxides", "ci 77491", "ci 77492", "ci 77499", "calamine",
    "kaolin clay", "bentonite clay", "french green clay", "rhassoul clay", "illite clay",
    "montmorillonite", "colloidal silica", "tapioca starch cosmetic", "rice starch",
    "oat starch", "aqua", "water", "eau", "purified water", "distilled water",
    "deionized water", "camellia sinensis water", "rice water", "oat milk extract",
    "zinc pca", "niacinamide zinc complex", "sulfur colloidal", "biotin topical",
    "inulin topical", "alpha glucan oligosaccharide", "prebiotic cosmetic complex",
]

# ---------------------------------------------------------------------------
# COSMETIC: MODERATE
# ---------------------------------------------------------------------------
COSMETIC_MODERATE_CORE = [
    # Mild/Standard Preservatives
    "phenoxyethanol", "2 phenoxyethanol", "ethylhexylglycerin", "caprylyl glycol",
    "1 2 hexanediol", "pentylene glycol", "benzyl alcohol", "dehydroacetic acid",
    "sodium benzoate cosmetic", "potassium sorbate cosmetic", "sorbic acid cosmetic",
    "chlorphenesin", "piroctone olamine", "caprylhydroxamic acid", "levulinic acid",
    "sodium levulinate", "anisic acid", "sodium anisate", "glyceryl caprylate",
    "salicylic preservative", "zinc pyrithione", "climbazole", "ketoconazole gentle",
    # Glycols & Solvents
    "butylene glycol", "propylene glycol", "1 2 propanediol", "propanediol",
    "dipropylene glycol", "hexylene glycol", "ethoxydiglycol", "dimethyl isosorbide",
    "methylpropanediol", "isopentyldiol", "glycereth 26", "peg 8", "peg 6",
    "peg 12", "peg 32", "peg 75", "peg 4", "ppg 14 butyl ether",
    # Silicones
    "dimethicone", "polydimethylsiloxane", "amodimethicone", "cyclopentasiloxane",
    "cyclomethicone", "cyclohexasiloxane", "phenyl trimethicone", "dimethiconol",
    "caprylyl methicone", "trimethylsiloxysilicate", "cetyl dimethicone",
    "peg 10 dimethicone", "peg 12 dimethicone", "vinyl dimethicone crosspolymer",
    "cetearyl methicone", "stearyl dimethicone", "polysilicone 11", "polysilicone 15",
    "trisiloxane", "bis peg 18 methyl ether",
    # Surfactants (Mild to Medium)
    "sodium laureth sulfate", "sles", "ammonium laureth sulfate", "sodium coco sulfate",
    "sodium myreth sulfate", "magnesium laureth sulfate", "tea laureth sulfate",
    "cocamidopropyl betaine", "coco betaine", "lauramidopropyl betaine",
    "coco glucoside", "decyl glucoside", "lauryl glucoside", "caprylyl capryl glucoside",
    "sodium cocoyl isethionate", "sodium lauroyl sarcosinate", "sodium cocoyl glutamate",
    "disodium laureth sulfosuccinate", "sodium methyl cocoyl taurate",
    "sodium lauroyl methyl isethionate", "sodium cocoamphoacetate",
    "lauramine oxide", "cocamide mea", "cocamide mipa", "peg 7 glyceryl cocoate",
    "sodium lauroyl lactylate",
    # Emulsifiers, Thickeners & Polymers
    "cetearyl alcohol", "cetyl alcohol", "stearyl alcohol", "behenyl alcohol",
    "arachidyl alcohol", "myristyl alcohol", "glyceryl stearate", "glyceryl stearate se",
    "glyceryl oleate", "glyceryl laurate", "polyglyceryl 3 diisostearate",
    "polyglyceryl 4 laurate", "polyglyceryl 6 distearate", "ceteareth 20", "ceteareth 12",
    "ceteareth 25", "steareth 2", "steareth 20", "steareth 21", "oleth 20", "laureth 4",
    "laureth 7", "laureth 9", "laureth 23", "polysorbate 20", "polysorbate 60",
    "polysorbate 80 cosmetic", "peg 40 hydrogenated castor oil",
    "peg 60 hydrogenated castor oil", "peg 100 stearate", "peg 120 methyl glucose dioleate",
    "peg 150 distearate", "peg 150 pentaerythrityl tetrastearate",
    "sorbitan oleate", "sorbitan stearate", "sorbitan isostearate", "carbomer",
    "acrylates copolymer", "acrylates c10 30 alkyl acrylate crosspolymer",
    "sodium polyacrylate", "ammonium acryloyldimethyltaurate", "xanthan gum cosmetic",
    "hydroxyethylcellulose", "hydroxypropylcellulose", "carrageenan cosmetic",
    "pvp", "vp va copolymer", "polyimide 1", "polyquaternium 7", "polyquaternium 10",
    "polyquaternium 11", "polyquaternium 37", "polyquaternium 44",
    "guar hydroxypropyltrimonium chloride", "behentrimonium chloride",
    "behentrimonium methosulfate", "cetrimonium chloride", "stearalkonium chloride",
    "quaternium 80", "quaternium 87", "palmitamidopropyltrimonium chloride",
    # Chelators, Buffers & Occlusives
    "disodium edta", "tetrasodium edta", "trisodium edta", "edta",
    "sodium phytate", "phytic acid", "sodium gluconate", "triethanolamine",
    "aminomethyl propanol", "tromethamine", "sodium hydroxide", "potassium hydroxide",
    "citric acid buffer", "sodium citrate buffer", "mineral oil", "paraffinum liquidum",
    "petrolatum", "white petrolatum", "microcrystalline wax", "ozokerite", "ceresin",
    "paraffin wax", "beeswax", "cera alba", "lanolin", "lanolin alcohol",
    "isopropyl myristate", "isopropyl palmitate", "ethylhexyl palmitate",
    "caprylic capric triglyceride", "c12 15 alkyl benzoate", "dicaprylyl carbonate",
    "coco caprylate", "coconut alkanes", "isohexadecane", "isododecane",
    "synthetic fluorphlogopite", "silica", "hydrated silica", "mica", "talc",
    "talc powder", "boron nitride", "nylon 12", "polymethyl methacrylate",
    "bismuth oxychloride", "magnesium stearate", "zinc stearate", "aluminum starch octenylsuccinate",
    # Modern/Moderate Chemical UV Filters & Strong Actives
    "octocrylene", "homosalate", "avobenzone", "butyl methoxydibenzoylmethane",
    "octisalate", "ethylhexyl salicylate", "bemotrizinol", "tinosorb s", "tinosorb m",
    "bis ethylhexyloxyphenol methoxyphenyl triazine", "ensulizole", "uvinul a plus",
    "diethylamino hydroxybenzoyl hexyl benzoate", "uvinul t 150", "ethylhexyl triazone",
    "mexoryl sx", "drometrizole trisiloxane", "iscotrizinol", "glycolic acid",
    "trichloroacetic acid mild", "benzoyl peroxide", "adapalene low",
    "witch hazel extract", "hamamelis virginiana water", "niacin flush",
    "aluminum chlorohydrate", "aluminum zirconium tetrachlorohydrex",
    # Essential Oils & Fragrance Allergens (Moderate)
    "limonene", "linalool", "geraniol", "citronellol", "citral", "eugenol",
    "isoeugenol", "coumarin", "farnesol", "benzyl benzoate", "benzyl salicylate",
    "benzyl cinnamate", "cinnamal", "cinnamyl alcohol", "hexyl cinnamal",
    "alpha isomethyl ionone", "lavender oil", "lavender essential oil",
    "lavandula angustifolia oil", "peppermint oil", "mentha piperita oil",
    "spearmint oil", "menthol", "camphor", "tea tree oil", "tea tree essential oil",
    "melaleuca alternifolia oil", "eucalyptus oil", "rosemary essential oil",
    "citrus peel oil", "sweet orange oil", "lemon peel oil", "bergamot oil",
    "grapefruit peel oil", "lime peel oil", "ylang ylang oil", "geranium oil",
    "clove leaf oil", "cinnamon bark oil", "sandalwood oil", "cedarwood oil",
    "patchouli oil", "vetiver oil", "lemongrass oil", "neroli oil",
]

# ---------------------------------------------------------------------------
# COSMETIC: BAD
# ---------------------------------------------------------------------------
COSMETIC_BAD_CORE = [
    # Harsh Sulfates & Sulfonates
    "sodium lauryl sulfate", "sls", "sodium dodecyl sulfate", "ammonium lauryl sulfate",
    "als", "tea lauryl sulfate", "sodium c14 16 olefin sulfonate",
    "sodium lauryl sulfoacetate harsh", "potassium lauryl sulfate",
    "magnesium lauryl sulfate", "sodium alkylbenzene sulfonate",
    "sodium dodecylbenzenesulfonate", "sodium laureth sulfate high",
    # Parabens
    "parabens", "paraben blend", "methylparaben", "ethylparaben", "propylparaben",
    "butylparaben", "isobutylparaben", "isopropylparaben", "benzylparaben",
    "heptylparaben", "pentylparaben", "phenylparaben", "sodium methylparaben",
    "sodium propylparaben", "sodium ethylparaben", "sodium butylparaben",
    # Fragrance & Perfume Blends
    "fragrance", "parfum", "perfume", "synthetic fragrance", "fragrance oil",
    "aroma blend", "fragrance parfum", "artificial perfume", "parfum fragrance",
    "synthetic perfume oil", "masking fragrance", "fragrance mix",
    "butylphenyl methylpropional", "lilial", "lyral",
    "hydroxyisohexyl 3 cyclohexene carboxaldehyde", "oakmoss extract",
    "evernia prunastri extract", "treemoss extract", "artificial musk",
    "musk xylene", "musk ketone", "galaxolide", "tonalide",
    # Drying Alcohols
    "alcohol denat", "denatured alcohol", "sd alcohol 40", "sd alcohol 40 b",
    "sd alcohol 3a", "sd alcohol 39 c", "isopropyl alcohol", "isopropanol",
    "ethanol drying", "ethyl alcohol drying", "methanol", "propyl alcohol",
    "alcohol denatured", "grain alcohol drying", "benzyl alcohol high",
    # Phthalates & Endocrine Disruptors
    "phthalates", "diethyl phthalate", "dep", "dibutyl phthalate", "dbp",
    "dimethyl phthalate", "dmp", "benzyl butyl phthalate", "bbp",
    "di 2 ethylhexyl phthalate", "dehp", "diisononyl phthalate", "dinp",
    "triclosan", "triclocarban", "bisphenol a", "bpa", "resorcinol",
    "nonoxynol 9", "nonylphenol ethoxylate", "octylphenol ethoxylate",
    "4 nonylphenol", "4 tert octylphenol",
    # High-Risk Chemical UV Filters
    "oxybenzone", "benzophenone 3", "benzophenone 4", "benzophenone 2",
    "benzophenone 1", "benzophenone", "sulisobenzone", "octinoxate",
    "ethylhexyl methoxycinnamate", "octyl methoxycinnamate", "4 methylbenzylidene camphor",
    "enzacamene", "padimate o", "paba", "aminobenzoic acid", "cinoxate",
    # Formaldehyde & Formaldehyde Releasers
    "formaldehyde", "formalin", "methylene glycol", "paraformaldehyde",
    "dmdm hydantoin", "imidazolidinyl urea", "diazolidinyl urea", "quaternium 15",
    "bronopol", "2 bromo 2 nitropropane 1 3 diol", "sodium hydroxymethylglycinate",
    "methenamine", "oxymethylene", "glyoxal", "glutaral", "glutaraldehyde",
    "benzylhemiformal", "5 bromo 5 nitro 1 3 dioxane", "tris hydroxymethyl nitromethane",
    # Strong Sensitizers (Isothiazolinones & Antioxidants)
    "methylisothiazolinone", "mit", "methylchloroisothiazolinone", "mcit",
    "benzisothiazolinone", "octylisothiazolinone", "dichlorooctylisothiazolinone",
    "iodopropynyl butylcarbamate", "ipbc", "thimerosal", "phenylmercuric acetate",
    "bha preservative", "butylated hydroxyanisole", "bht",
    "butylated hydroxytoluene", "tbhq cosmetic", "propyl gallate cosmetic",
    # Harsh Actives, Hair Dye Chemicals & Restricted Pigments
    "hydroquinone", "1 4 benzenediol", "monobenzone", "mercury compounds",
    "mercuric chloride", "calomel", "lead acetate", "lead oxide", "cadmium pigment",
    "chromium oxide harsh", "arsenic impurity", "coal tar", "coal tar dye",
    "p phenylenediamine", "ppd", "toluene 2 5 diamine", "m aminophenol",
    "p aminophenol", "2 nitro p phenylenediamine", "toluene", "benzene",
    "benzene impurity", "1 4 dioxane", "ethylene oxide", "acrolein",
    "chloroform", "vinyl chloride", "dichloromethane", "nitrosamine",
    # Ethanolamines & Harsh Industrial Surfactants
    "diethanolamine", "dea", "cocamide dea", "lauramide dea", "oleamide dea",
    "triethanolamine high", "tea high concentration", "monoethanolamine", "mea",
    "peg 4 laurate impure", "cyclic silicone d4", "cyclotetrasiloxane",
    "octamethylcyclotetrasiloxane", "decamethylcyclopentasiloxane high",
    "siloxane d4", "polyethylene microbeads", "polypropylene microbeads",
    "carbon black impure", "ci 19140 lake", "ci 15985 lake", "ci 16035 lake",
    "ci 42090 lake", "ci 17200 lake", "red 33 lake", "yellow 5 aluminum lake",
    "red 40 aluminum lake", "blue 1 aluminum lake", "acid violet 43",
    "acid red 33", "basic violet 14", "dispersed blue 1", "solvent red 23",
    "mineral oil unrefined", "petrolatum unrefined", "paraffin unrefined",
    "sodium lauryl ether sulfate impure", "retinyl palmitate harsh",
    "thioglycolic acid harsh", "ammonium thioglycolate", "calcium thioglycolate",
    "sodium bromate", "potassium persulfate", "ammonium persulfate",
    "formaldehyde resin", "tosylamide formaldehyde resin", "dibutyl adipate",
    "diethylhexyl adipate", "triphenyl phosphate", "tphp", "camphor synthetic harsh",
    "xylene", "styrene", "acrylonitrile", "carbon tetrachloride",
]


def main() -> None:
    buckets = [
        ("food", "good", FOOD_GOOD_CORE),
        ("food", "moderate", FOOD_MODERATE_CORE),
        ("food", "bad", FOOD_BAD_CORE),
        ("cosmetic", "good", COSMETIC_GOOD_CORE),
        ("cosmetic", "moderate", COSMETIC_MODERATE_CORE),
        ("cosmetic", "bad", COSMETIC_BAD_CORE),
    ]

    seen: set[tuple[str, str]] = set()
    rows: list[tuple[str, str, str]] = []

    for mode, label, items in buckets:
        for name in expand_variants(items):
            key = (mode, name)
            if key in seen:
                continue
            seen.add(key)
            rows.append((mode, name, label))

    with OUT_PATH.open("w", encoding="utf-8", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["mode", "name", "label"])
        writer.writerows(rows)

    counts = Counter((m, l) for m, _, l in rows)
    print(f"Wrote {len(rows)} unique rows to {OUT_PATH}")
    for mode in ("food", "cosmetic"):
        for label in ("good", "moderate", "bad"):
            print(f"  {mode:8s} / {label:8s}: {counts[(mode, label)]}")


if __name__ == "__main__":
    main()
