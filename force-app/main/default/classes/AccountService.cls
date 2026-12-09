public with sharing class AccountService {
    @AuraEnabled(cacheable=true)
    public static List<Account> getTopAccounts(Integer limitSize) {
        Integer queryLimit = (limitSize != null && limitSize > 0) ? limitSize : 10;
        return [
            SELECT Id, Name, Industry, AnnualRevenue, Rating
            FROM Account
            WITH SECURITY_ENFORCED
            ORDER BY CreatedDate DESC
            LIMIT :queryLimit
        ];
    }

    public static void updateAccountRating(List<Account> accounts) {
        for (Account acc : accounts) {
            if (acc.AnnualRevenue != null && acc.AnnualRevenue >= 1000000) {
                acc.Rating = 'Hot';
            } else if (acc.Rating == null) {
                acc.Rating = 'Warm';
            }
        }
    }
}