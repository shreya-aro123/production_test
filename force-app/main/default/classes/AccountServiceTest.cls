@IsTest
private class AccountServiceTest {
    @IsTest
    static void testAccountRatingAndQuery() {
        List<Account> testAccounts = new List<Account>{
            new Account(Name = 'Enterprise Corp', AnnualRevenue = 5000000, Industry = 'Technology'),
            new Account(Name = 'Small Biz LLC', AnnualRevenue = 50000, Industry = 'Retail')
        };

        Test.startTest();
        insert testAccounts;
        List<Account> results = AccountService.getTopAccounts(5);
        Test.stopTest();

        System.assertEquals(2, results.size(), 'Expected two accounts returned.');
        Map<String, Account> accMap = new Map<String, Account>();
        for (Account a : results) {
            accMap.put(a.Name, a);
        }
        System.assertEquals('Hot', accMap.get('Enterprise Corp').Rating);
        System.assertEquals('Warm', accMap.get('Small Biz LLC').Rating);
    }
}