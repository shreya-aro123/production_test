import { LightningElement, wire } from 'lwc';
import getTopAccounts from '@salesforce/apex/AccountService.getTopAccounts';

export default class SampleAccountCard extends LightningElement {
    @wire(getTopAccounts, { limitSize: 5 })
    accounts;
}