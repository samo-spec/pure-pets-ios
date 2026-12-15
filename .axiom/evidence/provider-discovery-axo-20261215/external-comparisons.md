# External comparison notes — provider discovery

These are pattern references, not templates to copy. They do not prove that Pure Pets supports the same filters or data.

## 1. Chewy — dog category and filter taxonomy

Source: https://www.chewy.com/b/dog-288

Observed in the indexed page: brand search, breed size, product category and lifestage are separate filter groups. This makes the filtering model legible when the underlying catalogue actually owns those dimensions.

Transferable lesson: group filters by user meaning, not by implementation field; show the active refinement clearly.

Do not transfer: Pure Pets provider discovery currently exposes provider name/about/city search and pet-category filtering only. Breed size, product category and lifestage filters are not supported by the inspected provider record/store contract.

## 2. Petco — pet-first taxonomy

Source: https://www.petco.com/webapp/wcs/stores/servlet/TopCategoriesDisplay

Observed in the indexed navigation: users can enter by pet type (dog, cat, fish, small animal, reptile, bird), then browse category groups such as food, treats, health, supplies and toys. Pharmacy and services are also separate top-level routes.

Transferable lesson: pet type is a strong primary context in a pet marketplace; keep it understandable and easy to change.

Do not transfer: do not add product-category or service filters to this provider directory unless the data model and backend are explicitly extended.

## 3. Amazon — pet supplies browse hierarchy

Source: https://www.commercedna.com/amazon.com/browseNodeLookup/2619534011.html

Observed hierarchy: the Pet Supplies root has separate child browse nodes for dogs, cats, fish/aquatic pets, birds, horses, reptiles/amphibians and small animals.

Transferable lesson: a stable pet taxonomy makes category-first navigation predictable and scalable.

Do not transfer: this is a category hierarchy reference, not evidence for Pure Pets product availability, ranking or sales signals.

## Comparative conclusion

The strongest transferable pattern is a clear pet-context selector combined with one search path and one explicit discovery-mode control. The references do not justify new product, breed, price, sales-rank, location or lifestage filters. Keep Pure Pets' current provider data contract authoritative.
